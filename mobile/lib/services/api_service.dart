import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  const ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class ApiService {
  static const String _envBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://campus-secure.vercel.app/api/v1',
  );
  static const Duration _loginTimeout = Duration(seconds: 45);
  static const Duration _requestTimeout = Duration(seconds: 25);

  static String _normalizeBaseUrl(String raw) {
    final trimmed = raw.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.isEmpty) return '';
    if (trimmed.toLowerCase().endsWith('/api/v1')) return trimmed;
    return '$trimmed/api/v1';
  }

  static String get defaultBaseUrl {
    if (kIsWeb && (Uri.base.host == 'localhost' || Uri.base.host == '127.0.0.1')) {
      return 'http://${Uri.base.host}:8000/api/v1';
    }
    return _normalizeBaseUrl(_envBaseUrl);
  }

  static String _token = '';

  static dynamic _decodeUtf8Json(http.Response response) {
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  static Map<String, dynamic>? _tryDecodeJsonMap(http.Response response) {
    try {
      final decoded = _decodeUtf8Json(response);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return null;
  }

  static String _extractErrorMessage(http.Response response, String fallback) {
    final err = _tryDecodeJsonMap(response);
    final detail = err?['detail'];
    if (detail is String && detail.trim().isNotEmpty) {
      return detail.trim();
    }
    if (detail is List && detail.isNotEmpty) {
      final first = detail.first;
      if (first is Map && first['msg'] is String) {
        return first['msg'].toString();
      }
    }
    return '$fallback (HTTP ${response.statusCode})';
  }

  static Future<String> getBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('api_base_url')?.trim() ?? '';
    if (saved.isEmpty ||
        saved.contains('10.11.48.236') ||
        saved.contains('backend-production-19f741ab.up.railway.app')) {
      if (saved.isNotEmpty) {
        await prefs.remove('api_base_url');
      }
      return defaultBaseUrl;
    }
    return _normalizeBaseUrl(saved);
  }

  static Future<void> setBaseUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    final normalized = _normalizeBaseUrl(url);
    if (normalized.isEmpty) {
      await prefs.remove('api_base_url');
    } else {
      await prefs.setString('api_base_url', normalized);
    }
  }

  static Future<String> getOriginUrl() async {
    final baseUrl = await getBaseUrl();
    return baseUrl.replaceFirst(RegExp(r'/api/v1/?$'), '');
  }

  static String resolveMediaUrlSync(String? src, {String? origin}) {
    if (src == null || src.trim().isEmpty) return '';
    final cleaned = src.trim();
    if (cleaned.startsWith('data:') ||
        cleaned.startsWith('http://') ||
        cleaned.startsWith('https://')) {
      return cleaned;
    }
    if (cleaned.startsWith('/')) {
      final baseOrigin = (origin ?? defaultBaseUrl).replaceFirst(RegExp(r'/api/v1/?$'), '');
      return '$baseOrigin$cleaned';
    }
    return cleaned;
  }

  static Future<String> resolveMediaUrl(String? src) async {
    final origin = await getOriginUrl();
    return resolveMediaUrlSync(src, origin: origin);
  }

  static String generateClientSubmissionId() {
    final rand = Random();
    final suffix = List.generate(10, (_) => rand.nextInt(36).toRadixString(36)).join();
    return 'rpt-${DateTime.now().millisecondsSinceEpoch}-$suffix';
  }

  static Future<String> getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString('device_id')?.trim() ?? '';
    if (existing.isNotEmpty) return existing;
    final rand = Random();
    final suffix = List.generate(12, (_) => rand.nextInt(36).toRadixString(36)).join();
    final created = 'flutter-$suffix';
    await prefs.setString('device_id', created);
    return created;
  }

  static Future<void> saveToken(String token) async {
    _token = token;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('jwt_token', token);
  }

  static Future<void> clearToken() async {
    _token = '';
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('jwt_token');
  }

  static Future<String?> getToken() async {
    if (_token.isNotEmpty) return _token;
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString('jwt_token') ?? '';
    return _token.isNotEmpty ? _token : null;
  }

  static Future<Map<String, String>> _headers() async {
    final token = await getToken();
    final headers = {
      'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
    };
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  // 1. Authentication
  static Future<Map<String, dynamic>> login(String username, String password) async {
    final trimmedUsername = username.trim();
    if (trimmedUsername.isEmpty) {
      throw const ApiException('Username or mobile number is required.');
    }
    if (password.isEmpty) {
      throw const ApiException('Password is required.');
    }

    final digitsOnly = trimmedUsername.replaceAll(RegExp(r'\D'), '');
    final loginIdentifier =
        (!trimmedUsername.contains('@') &&
                digitsOnly.length >= 10 &&
                trimmedUsername.length <= 16 &&
                RegExp(r'^[\d\s+\-()]+$').hasMatch(trimmedUsername))
            ? digitsOnly.substring(digitsOnly.length - 10)
            : trimmedUsername;

    final baseUrl = await getBaseUrl();
    final deviceId = await getOrCreateDeviceId();
    final uri = Uri.parse('$baseUrl/auth/login');
    final body = jsonEncode({
      'username': loginIdentifier,
      'password': password,
      'device_id': deviceId,
    });

    Future<http.Response> sendOnce() => http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json; charset=utf-8',
            'Accept': 'application/json',
          },
          body: body,
        )
        .timeout(_loginTimeout);

    http.Response response;
    try {
      response = await sendOnce();
      if (response.statusCode == 502 || response.statusCode == 503 || response.statusCode == 504) {
        response = await sendOnce();
      }
    } on TimeoutException {
      try {
        response = await sendOnce();
      } on TimeoutException {
        throw const ApiException('Server timed out while waking up. Please try again.');
      } on http.ClientException {
        throw const ApiException('Unable to reach server. Please check your internet connection.');
      }
    } on http.ClientException {
      try {
        response = await sendOnce();
      } catch (_) {
        throw const ApiException('Unable to reach server. Please check your internet connection.');
      }
    } catch (_) {
      throw const ApiException('Unable to reach server. Please check your internet connection.');
    }

    if (response.statusCode == 200) {
      final data = _tryDecodeJsonMap(response);
      final token = data?['access_token'];
      if (data == null || token is! String || token.trim().isEmpty) {
        throw const ApiException('Unexpected login response from server.');
      }
      await saveToken(token);
      return data;
    }

    throw ApiException(
      _extractErrorMessage(response, 'Incorrect username or password'),
      statusCode: response.statusCode,
    );
  }

  static Future<void> logout() async {
    try {
      final baseUrl = await getBaseUrl();
      final headers = await _headers();
      final deviceId = await getOrCreateDeviceId();
      await http
          .post(
            Uri.parse('$baseUrl/auth/logout'),
            headers: headers,
            body: jsonEncode({'device_id': deviceId}),
          )
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // Best-effort server logout; always clear local token below.
    } finally {
      await clearToken();
    }
  }

  static Future<Map<String, dynamic>> getCurrentUser() async {
    final baseUrl = await getBaseUrl();
    final headers = await _headers();
    final response = await http
        .get(Uri.parse('$baseUrl/auth/me'), headers: headers)
        .timeout(_requestTimeout);
    if (response.statusCode == 200) {
      return _decodeUtf8Json(response) as Map<String, dynamic>;
    }
    throw ApiException(
      _extractErrorMessage(response, 'Failed to load user profile'),
      statusCode: response.statusCode,
    );
  }

  // 2. Access Logs & Locations
  static Future<List<String>> getCampusLocations() async {
    final baseUrl = await getBaseUrl();
    final headers = await _headers();
    final response = await http
        .get(Uri.parse('$baseUrl/access-logs/locations'), headers: headers)
        .timeout(_requestTimeout);
    if (response.statusCode == 200) {
      final raw = _decodeUtf8Json(response);
      if (raw is List) {
        return raw.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
      }
    }
    return const [];
  }

  static Future<List<dynamic>> getAccessLogs({
    String? personType,
    String? reviewStatus,
    String? verificationStatus,
    String? query,
    int limit = 200,
  }) async {
    final baseUrl = await getBaseUrl();
    final headers = await _headers();
    final uri = Uri.parse('$baseUrl/access-logs/').replace(queryParameters: {
      if (personType != null && personType != 'All') 'person_type': personType,
      if (reviewStatus != null && reviewStatus != 'All') 'review_status': reviewStatus,
      if (verificationStatus != null && verificationStatus.isNotEmpty)
        'verification_status': verificationStatus,
      if (query != null && query.isNotEmpty) 'query': query,
      'limit': limit.toString(),
    });
    final response = await http.get(uri, headers: headers).timeout(_requestTimeout);
    if (response.statusCode == 200) {
      return _decodeUtf8Json(response) as List<dynamic>;
    }
    throw ApiException(
      _extractErrorMessage(response, 'Failed to load access logs'),
      statusCode: response.statusCode,
    );
  }

  static Future<Map<String, dynamic>> logAccessEvent(Map<String, dynamic> logData) async {
    final baseUrl = await getBaseUrl();
    final headers = await _headers();
    final response = await http
        .post(
          Uri.parse('$baseUrl/access-logs/'),
          headers: headers,
          body: jsonEncode(logData),
        )
        .timeout(_requestTimeout);
    if (response.statusCode == 201 || response.statusCode == 200) {
      return _decodeUtf8Json(response) as Map<String, dynamic>;
    }
    throw ApiException(
      _extractErrorMessage(response, 'Failed to record access log'),
      statusCode: response.statusCode,
    );
  }

  static Future<Map<String, dynamic>> recordUnauthorizedAccess({
    String name = 'External Visitor',
    String? phoneNumber,
    required String locationBlock,
    required String guardName,
    String? notes,
    String? imageBase64,
    String? proofPhoto,
    String? voiceNote,
    String? logId,
  }) async {
    final baseUrl = await getBaseUrl();
    final headers = await _headers();
    final payload = <String, dynamic>{
      'name': name.trim().isNotEmpty ? name.trim() : 'External Visitor',
      'phone_number': (phoneNumber ?? '').trim().isNotEmpty ? phoneNumber!.trim() : null,
      'location_block': locationBlock.trim().isNotEmpty ? locationBlock.trim() : 'Gate 1 Main Entrance',
      'guard_name': guardName.trim().isNotEmpty ? guardName.trim() : 'Security Officer',
      'notes': notes?.trim(),
      'image_base64': imageBase64,
      'proof_photo': proofPhoto,
      'voice_note': voiceNote,
      'log_id': logId,
    };
    final response = await http
        .post(
          Uri.parse('$baseUrl/access-logs/unauthorized'),
          headers: headers,
          body: jsonEncode(payload),
        )
        .timeout(_requestTimeout);
    if (response.statusCode == 200 || response.statusCode == 201) {
      return _decodeUtf8Json(response) as Map<String, dynamic>;
    }
    throw ApiException(
      _extractErrorMessage(response, 'Failed to record unauthorized event'),
      statusCode: response.statusCode,
    );
  }

  static Future<Map<String, dynamic>> reviewAccessLog(
    dynamic logId,
    String actionType,
    String reason, {
    Map<String, dynamic>? extraFields,
  }) async {
    final baseUrl = await getBaseUrl();
    final headers = await _headers();
    final body = <String, dynamic>{
      'action_type': actionType,
      'reason': reason,
      ...?extraFields,
    };
    final encodedId = Uri.encodeComponent(logId.toString());
    final response = await http
        .post(
          Uri.parse('$baseUrl/access-logs/$encodedId/review'),
          headers: headers,
          body: jsonEncode(body),
        )
        .timeout(_requestTimeout);
    if (response.statusCode == 200) {
      return _decodeUtf8Json(response) as Map<String, dynamic>;
    }
    throw ApiException(
      _extractErrorMessage(response, 'Failed to submit review'),
      statusCode: response.statusCode,
    );
  }

  // 3. Security Reports
  static Future<List<Map<String, dynamic>>> getReports({
    String? statusFilter,
    String? classification,
    int limit = 100,
  }) async {
    final baseUrl = await getBaseUrl();
    final headers = await _headers();
    final uri = Uri.parse('$baseUrl/reports/').replace(queryParameters: {
      if (statusFilter != null && statusFilter.isNotEmpty) 'status': statusFilter,
      if (classification != null && classification.isNotEmpty) 'classification': classification,
      'limit': limit.toString(),
    });
    final response = await http.get(uri, headers: headers).timeout(_requestTimeout);
    if (response.statusCode == 200) {
      final decoded = _decodeUtf8Json(response);
      if (decoded is List) {
        return decoded.whereType<Map<String, dynamic>>().toList();
      }
      return const [];
    }
    throw ApiException(
      _extractErrorMessage(response, 'Failed to load security reports'),
      statusCode: response.statusCode,
    );
  }

  static Future<Map<String, dynamic>> submitSecurityReport(Map<String, dynamic> reportData) async {
    final baseUrl = await getBaseUrl();
    final headers = await _headers();
    final sanitized = Map<String, dynamic>.from(reportData);
    sanitized['comments'] = (sanitized['comments'] ?? '').toString();
    sanitized.putIfAbsent('client_submission_id', generateClientSubmissionId);
    final response = await http
        .post(
          Uri.parse('$baseUrl/reports/'),
          headers: headers,
          body: jsonEncode(sanitized),
        )
        .timeout(_requestTimeout);
    if (response.statusCode == 200 || response.statusCode == 201) {
      return _decodeUtf8Json(response) as Map<String, dynamic>;
    }
    throw ApiException(
      _extractErrorMessage(response, 'Failed to submit security report'),
      statusCode: response.statusCode,
    );
  }

  static Future<Map<String, dynamic>> submitDirectActionReport(
    Map<String, dynamic> payload,
  ) async {
    final baseUrl = await getBaseUrl();
    final headers = await _headers();
    final body = Map<String, dynamic>.from(payload);
    body.putIfAbsent('client_submission_id', generateClientSubmissionId);
    final response = await http
        .post(
          Uri.parse('$baseUrl/reports/action-report'),
          headers: headers,
          body: jsonEncode(body),
        )
        .timeout(_requestTimeout);
    if (response.statusCode == 200 || response.statusCode == 201) {
      return _decodeUtf8Json(response) as Map<String, dynamic>;
    }
    throw ApiException(
      _extractErrorMessage(response, 'Failed to store action report'),
      statusCode: response.statusCode,
    );
  }

  static Future<Map<String, dynamic>> recordMaintenanceReport(
    String reportId, {
    required String comments,
    String? proofPhoto,
    String? voiceNote,
  }) async {
    final baseUrl = await getBaseUrl();
    final headers = await _headers();
    final encodedId = Uri.encodeComponent(reportId.trim());
    final response = await http
        .post(
          Uri.parse('$baseUrl/reports/$encodedId/maintenance'),
          headers: headers,
          body: jsonEncode({
            'comments': comments.trim(),
            if (proofPhoto != null && proofPhoto.trim().isNotEmpty) 'proof_photo': proofPhoto,
            if (voiceNote != null && voiceNote.trim().isNotEmpty) 'voice_note': voiceNote,
          }),
        )
        .timeout(_requestTimeout);
    if (response.statusCode == 200) {
      return _decodeUtf8Json(response) as Map<String, dynamic>;
    }
    throw ApiException(
      _extractErrorMessage(response, 'Failed to record maintenance notes'),
      statusCode: response.statusCode,
    );
  }

  static Future<Map<String, dynamic>> escalateReportToCso(
    String reportId, {
    required String comments,
    String? proofPhoto,
    String? voiceNote,
  }) async {
    final baseUrl = await getBaseUrl();
    final headers = await _headers();
    final encodedId = Uri.encodeComponent(reportId.trim());
    final response = await http
        .post(
          Uri.parse('$baseUrl/reports/$encodedId/escalate'),
          headers: headers,
          body: jsonEncode({
            'comments': comments.trim(),
            if (proofPhoto != null && proofPhoto.trim().isNotEmpty) 'proof_photo': proofPhoto,
            if (voiceNote != null && voiceNote.trim().isNotEmpty) 'voice_note': voiceNote,
          }),
        )
        .timeout(_requestTimeout);
    if (response.statusCode == 200) {
      return _decodeUtf8Json(response) as Map<String, dynamic>;
    }
    throw ApiException(
      _extractErrorMessage(response, 'Failed to escalate report to CSO'),
      statusCode: response.statusCode,
    );
  }

  static Future<List<Map<String, dynamic>>> getWorklogScanSummary() async {
    final baseUrl = await getBaseUrl();
    final headers = await _headers();
    final response = await http
        .get(Uri.parse('$baseUrl/access-logs/worklog-scan-summary'), headers: headers)
        .timeout(_requestTimeout);
    if (response.statusCode == 200) {
      final decoded = _decodeUtf8Json(response);
      if (decoded is List) {
        return decoded.whereType<Map<String, dynamic>>().toList();
      }
      return const [];
    }
    throw ApiException(
      _extractErrorMessage(response, 'Failed to load officer worklog summary'),
      statusCode: response.statusCode,
    );
  }

  // 4. Students Lookup
  static Future<Map<String, dynamic>?> getStudentByRegister(String registerNumber) async {
    final reg = registerNumber.trim();
    if (reg.isEmpty) return null;
    final baseUrl = await getBaseUrl();
    final headers = await _headers();
    final encoded = Uri.encodeComponent(reg);
    final response = await http
        .get(Uri.parse('$baseUrl/students/by-register/$encoded'), headers: headers)
        .timeout(_requestTimeout);
    if (response.statusCode == 200) {
      return _decodeUtf8Json(response) as Map<String, dynamic>;
    }
    if (response.statusCode == 404) return null;
    throw ApiException(
      _extractErrorMessage(response, 'Failed to fetch student details'),
      statusCode: response.statusCode,
    );
  }

  // 5. Visitor Passes
  static Future<List<dynamic>> getVisitorPasses({String? query, String? status}) async {
    final baseUrl = await getBaseUrl();
    final headers = await _headers();
    final uri = Uri.parse('$baseUrl/visitor-passes/').replace(queryParameters: {
      if (query != null && query.isNotEmpty) 'query': query,
      if (status != null && status != 'All') 'status': status,
    });
    final response = await http.get(uri, headers: headers).timeout(_requestTimeout);
    if (response.statusCode == 200) {
      return _decodeUtf8Json(response) as List<dynamic>;
    }
    throw ApiException(
      _extractErrorMessage(response, 'Failed to load visitor passes'),
      statusCode: response.statusCode,
    );
  }

  static Future<Map<String, dynamic>> createVisitorPass(Map<String, dynamic> passDraft) async {
    final baseUrl = await getBaseUrl();
    final headers = await _headers();
    final response = await http
        .post(
          Uri.parse('$baseUrl/visitor-passes/'),
          headers: headers,
          body: jsonEncode(passDraft),
        )
        .timeout(_requestTimeout);
    if (response.statusCode == 201) {
      return _decodeUtf8Json(response) as Map<String, dynamic>;
    }
    throw ApiException(
      _extractErrorMessage(response, 'Failed to issue visitor pass'),
      statusCode: response.statusCode,
    );
  }

  static Future<Map<String, dynamic>> cancelVisitorPass(int passId, String reason) async {
    final baseUrl = await getBaseUrl();
    final headers = await _headers();
    final response = await http
        .post(
          Uri.parse('$baseUrl/visitor-passes/$passId/cancel'),
          headers: headers,
          body: jsonEncode({'reason': reason}),
        )
        .timeout(_requestTimeout);
    if (response.statusCode == 200) {
      return _decodeUtf8Json(response) as Map<String, dynamic>;
    }
    throw ApiException(
      _extractErrorMessage(response, 'Failed to cancel pass'),
      statusCode: response.statusCode,
    );
  }

  // 6. Face & Biometric Verification
  static Future<Map<String, dynamic>> verifyFace({
    String? imageBase64,
    String? registerNumber,
    String? expectedIdentifier,
    String locationBlock = 'Gate 1 Main Entrance',
    String guardName = 'Security Officer',
  }) async {
    final baseUrl = await getBaseUrl();
    final headers = await _headers();
    final payload = <String, dynamic>{
      if (imageBase64 != null && imageBase64.isNotEmpty) 'image_base64': imageBase64,
      if (registerNumber != null && registerNumber.isNotEmpty) 'register_number': registerNumber,
      if (expectedIdentifier != null && expectedIdentifier.isNotEmpty)
        'expected_identifier': expectedIdentifier,
      'location_block': locationBlock,
      'guard_name': guardName,
    };
    final response = await http
        .post(
          Uri.parse('$baseUrl/ai/verify-face'),
          headers: headers,
          body: jsonEncode(payload),
        )
        .timeout(_requestTimeout);
    if (response.statusCode == 200) {
      return _decodeUtf8Json(response) as Map<String, dynamic>;
    }
    throw ApiException(
      _extractErrorMessage(response, 'Face verification failed'),
      statusCode: response.statusCode,
    );
  }

  // 7. Guards & Supervisors
  static Future<List<dynamic>> getGuards() async {
    final baseUrl = await getBaseUrl();
    final headers = await _headers();
    final response = await http.get(Uri.parse('$baseUrl/guards/'), headers: headers).timeout(_requestTimeout);
    if (response.statusCode == 200) {
      return _decodeUtf8Json(response) as List<dynamic>;
    }
    throw ApiException(
      _extractErrorMessage(response, 'Failed to load guards'),
      statusCode: response.statusCode,
    );
  }

  static Future<List<dynamic>> getAssignedGuards() async {
    final baseUrl = await getBaseUrl();
    final headers = await _headers();
    final response = await http
        .get(Uri.parse('$baseUrl/guards/assigned'), headers: headers)
        .timeout(_requestTimeout);
    if (response.statusCode == 200) {
      return _decodeUtf8Json(response) as List<dynamic>;
    }
    throw ApiException(
      _extractErrorMessage(response, 'Failed to load assigned guards'),
      statusCode: response.statusCode,
    );
  }

  static Future<Map<String, dynamic>> createGuard(Map<String, dynamic> guardData) async {
    final baseUrl = await getBaseUrl();
    final headers = await _headers();
    final response = await http
        .post(
          Uri.parse('$baseUrl/guards/'),
          headers: headers,
          body: jsonEncode(guardData),
        )
        .timeout(_requestTimeout);
    if (response.statusCode == 200) {
      return _decodeUtf8Json(response) as Map<String, dynamic>;
    }
    throw ApiException(
      _extractErrorMessage(response, 'Failed to create guard'),
      statusCode: response.statusCode,
    );
  }

  // 8. Bulk Import
  static Future<Map<String, dynamic>> previewBulkExcel(Uint8List bytes, String filename) async {
    final baseUrl = await getBaseUrl();
    final headers = await _headers();
    headers.remove('Content-Type');

    final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/bulk-import/preview'));
    request.headers.addAll(headers);
    request.files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));

    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);
    if (response.statusCode == 200) {
      return _decodeUtf8Json(response) as Map<String, dynamic>;
    }
    throw ApiException(
      _extractErrorMessage(response, 'Failed to preview bulk file'),
      statusCode: response.statusCode,
    );
  }

  static Future<Map<String, dynamic>> confirmBulkImport(Map<String, dynamic> requestBody) async {
    final baseUrl = await getBaseUrl();
    final headers = await _headers();
    final response = await http
        .post(
          Uri.parse('$baseUrl/bulk-import/confirm'),
          headers: headers,
          body: jsonEncode(requestBody),
        )
        .timeout(_requestTimeout);
    if (response.statusCode == 200) {
      return _decodeUtf8Json(response) as Map<String, dynamic>;
    }
    throw ApiException(
      _extractErrorMessage(response, 'Failed to issue bulk passes'),
      statusCode: response.statusCode,
    );
  }
}
