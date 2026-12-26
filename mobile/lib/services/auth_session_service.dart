import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';

const List<String> kCanonicalInstitutions = [
  'Faculty of Engineering and Technology',
  'FLABS',
  'Faculty of Management',
  'College of Physiotherapy',
  'College of Occupational Therapy',
  'Allied Health Sciences',
  'Institute of Hotel Management',
  'TSRMMCHRC',
  'TSRMMCHRC - Allied Health Sciences',
  'SRM TRP Engineering College',
  'SRM Trichy Arts and Science College',
  'SRM Trichy College of Nursing',
];

const String kDefaultInstitution = 'Faculty of Engineering and Technology';

String institutionNameFromId(int? id) {
  if (id == null || id < 1 || id > kCanonicalInstitutions.length) {
    return kDefaultInstitution;
  }
  return kCanonicalInstitutions[id - 1];
}

String normalizeInstitutionName(String? raw, {String fallback = kDefaultInstitution}) {
  final clean = (raw ?? '').trim();
  if (clean.isEmpty) return fallback;
  final low = clean.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  for (final name in kCanonicalInstitutions) {
    if (name.toLowerCase() == low) return name;
  }
  if (low.contains('tsrmmchrc') || low.contains('mchrc') || low.contains('medical college')) {
    return (low.contains('allied') || low.contains('ahs'))
        ? 'TSRMMCHRC - Allied Health Sciences'
        : 'TSRMMCHRC';
  }
  if (low.contains('trp') || low.contains('easwari') || low == 'institution c') {
    return 'SRM TRP Engineering College';
  }
  if (low.contains('arts and science') || low == 'srmtasc') {
    return 'SRM Trichy Arts and Science College';
  }
  if (low.contains('nursing') || low == 'srmcon') {
    return 'SRM Trichy College of Nursing';
  }
  if (low.contains('occupational') || low == 'cot') {
    return 'College of Occupational Therapy';
  }
  if (low.contains('physiotherapy') || low == 'cpt') {
    return 'College of Physiotherapy';
  }
  if (low.contains('hotel management') || low == 'ihm') {
    return 'Institute of Hotel Management';
  }
  if (low.contains('allied health') || low == 'ahs') {
    return 'Allied Health Sciences';
  }
  if (low.contains('management') || low == 'fom') {
    return 'Faculty of Management';
  }
  if (low.contains('flabs') || low.contains('liberal arts')) {
    return 'FLABS';
  }
  if (low.contains('engineering and technology') || low == 'fet') {
    return 'Faculty of Engineering and Technology';
  }
  return fallback;
}

class UserSession {
  final String role;
  final int? userId;
  final String username;
  final String fullName;
  final String? email;
  final String? phoneNumber;
  final int? institutionId;
  final String institutionName;
  final String? workLocation;
  final String? token;
  final String? refreshToken;
  final String? deviceId;
  final int timestamp;

  const UserSession({
    required this.role,
    this.userId,
    required this.username,
    required this.fullName,
    this.email,
    this.phoneNumber,
    this.institutionId,
    this.institutionName = kDefaultInstitution,
    this.workLocation,
    this.token,
    this.refreshToken,
    this.deviceId,
    required this.timestamp,
  });

  String get effectiveLocation {
    final loc = (workLocation ?? '').trim();
    if (loc.isNotEmpty) return loc;
    if (role == 'supervisor') return 'Main Campus';
    return 'Main Gate';
  }

  String get initials {
    final parts = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .map((e) => e[0].toUpperCase())
        .toList();
    if (parts.isNotEmpty) {
      return parts.take(2).join();
    }
    return role == 'supervisor' ? 'CS' : 'SG';
  }

  UserSession copyWith({
    String? role,
    int? userId,
    String? username,
    String? fullName,
    String? email,
    String? phoneNumber,
    int? institutionId,
    String? institutionName,
    String? workLocation,
    String? token,
    String? refreshToken,
    String? deviceId,
    int? timestamp,
  }) {
    return UserSession(
      role: role ?? this.role,
      userId: userId ?? this.userId,
      username: username ?? this.username,
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      institutionId: institutionId ?? this.institutionId,
      institutionName: institutionName ?? this.institutionName,
      workLocation: workLocation ?? this.workLocation,
      token: token ?? this.token,
      refreshToken: refreshToken ?? this.refreshToken,
      deviceId: deviceId ?? this.deviceId,
      timestamp: timestamp ?? this.timestamp,
    );
  }

  Map<String, dynamic> toJson() => {
        'role': role,
        'user_id': userId,
        'username': username,
        'full_name': fullName,
        'email': email,
        'phone_number': phoneNumber,
        'institution_id': institutionId,
        'institution_name': institutionName,
        'work_location': workLocation,
        'token': token,
        'refresh_token': refreshToken,
        'device_id': deviceId,
        'timestamp': timestamp,
      };

  factory UserSession.fromJson(Map<String, dynamic> json) {
    final instId = json['institution_id'] is int
        ? json['institution_id'] as int
        : int.tryParse('${json['institution_id'] ?? ''}');
    final rawInst = json['institution_name']?.toString();
    return UserSession(
      role: (json['role'] ?? 'security').toString(),
      userId: json['user_id'] is int
          ? json['user_id'] as int
          : int.tryParse('${json['user_id'] ?? ''}'),
      username: (json['username'] ?? '').toString(),
      fullName: (json['full_name'] ?? '').toString(),
      email: json['email']?.toString(),
      phoneNumber: (json['phone_number'] ?? json['phone'])?.toString(),
      institutionId: instId,
      institutionName: normalizeInstitutionName(
        rawInst,
        fallback: institutionNameFromId(instId),
      ),
      workLocation: json['work_location']?.toString(),
      token: (json['token'] ?? json['access_token'])?.toString(),
      refreshToken: json['refresh_token']?.toString(),
      deviceId: json['device_id']?.toString(),
      timestamp: json['timestamp'] is int
          ? json['timestamp'] as int
          : DateTime.now().millisecondsSinceEpoch,
    );
  }

  factory UserSession.fromLoginResponse(Map<String, dynamic> res) {
    final instId = res['institution_id'] is int
        ? res['institution_id'] as int
        : int.tryParse('${res['institution_id'] ?? ''}');
    final rawInst = res['institution_name']?.toString();
    final role = (res['role'] ?? 'security').toString();
    return UserSession(
      role: role,
      userId: res['user_id'] is int ? res['user_id'] as int : int.tryParse('${res['user_id'] ?? ''}'),
      username: (res['username'] ?? '').toString(),
      fullName: (res['full_name'] ?? '').toString(),
      email: res['email']?.toString(),
      phoneNumber: res['phone']?.toString(),
      institutionId: instId,
      institutionName: normalizeInstitutionName(
        rawInst,
        fallback: institutionNameFromId(instId),
      ),
      workLocation: res['work_location']?.toString() ?? (role == 'supervisor' ? 'Main Campus' : 'Main Gate'),
      token: res['access_token']?.toString(),
      refreshToken: res['refresh_token']?.toString(),
      deviceId: res['device_id']?.toString(),
      timestamp: DateTime.now().millisecondsSinceEpoch,
    );
  }
}

class AuthSessionService extends ChangeNotifier {
  AuthSessionService._();

  static final AuthSessionService instance = AuthSessionService._();
  static const String _sessionKey = 'campus_secure_auth_session';

  UserSession? _current;
  String? _expiredNotice;

  UserSession? get current => _current;
  String? get expiredNotice => _expiredNotice;

  Future<UserSession?> loadStoredSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_sessionKey);
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final loaded = UserSession.fromJson(decoded);
          if ((loaded.token ?? '').trim().isNotEmpty) {
            _current = loaded;
            await ApiService.saveToken(loaded.token!);
            notifyListeners();
            return loaded;
          }
        }
      }
    } catch (_) {}
    _current = null;
    notifyListeners();
    return null;
  }

  Future<void> saveSession(UserSession session) async {
    _current = session;
    _expiredNotice = null;
    notifyListeners();
    if (session.token != null && session.token!.isNotEmpty) {
      await ApiService.saveToken(session.token!);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_sessionKey, jsonEncode(session.toJson()));
    } catch (_) {}
  }

  Future<UserSession?> hydrateFromBackend() async {
    final stored = _current ?? await loadStoredSession();
    if (stored == null || (stored.token ?? '').trim().isEmpty) {
      return null;
    }

    try {
      final me = await ApiService.getCurrentUser();
      final instId = me['institution_id'] is int
          ? me['institution_id'] as int
          : stored.institutionId;
      final hydrated = stored.copyWith(
        userId: me['id'] is int ? me['id'] as int : stored.userId,
        username: me['username']?.toString() ?? stored.username,
        fullName: me['full_name']?.toString() ?? stored.fullName,
        email: me['email']?.toString() ?? stored.email,
        phoneNumber: me['phone']?.toString() ?? stored.phoneNumber,
        role: me['role']?.toString() ?? stored.role,
        institutionId: instId,
        institutionName: normalizeInstitutionName(
          me['institution_name']?.toString(),
          fallback: instId != null ? institutionNameFromId(instId) : stored.institutionName,
        ),
      );
      await saveSession(hydrated);
      return hydrated;
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        await clearSession(
          notice: 'Your session expired or was signed out. Please sign in again.',
        );
        return null;
      }
      return stored;
    } catch (_) {
      return stored;
    }
  }

  Future<void> clearSession({String? notice}) async {
    _current = null;
    _expiredNotice = notice;
    notifyListeners();
    await ApiService.clearToken();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_sessionKey);
    } catch (_) {}
  }

  void clearNotice() {
    if (_expiredNotice == null) return;
    _expiredNotice = null;
    notifyListeners();
  }
}
