import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/auth_session_service.dart';

const int kFaceMatchAuthThreshold = 85;
const int kFaceMatchMinVerifyThreshold = 75;

enum PhotoDeviationCategory {
  unauthorised,
  transport,
  hosteller,
  dayscholar,
  neutral,
}

PhotoDeviationCategory resolvePhotoDeviationCategory({
  bool isUnauthorized = false,
  String? accommodationType,
  String? residence,
  String? transportationType,
  String? transport,
  String? routeNumber,
}) {
  if (isUnauthorized) return PhotoDeviationCategory.unauthorised;

  final transportVal = (transportationType ?? transport ?? '').trim().toLowerCase();
  final hasBusRoute = (routeNumber ?? '').trim().isNotEmpty;
  if (transportVal == 'college bus' ||
      transportVal == 'transport' ||
      transportVal == 'transporter' ||
      hasBusRoute) {
    return PhotoDeviationCategory.transport;
  }

  final acc = (accommodationType ?? residence ?? '').trim().toLowerCase();
  if (acc == 'hosteller' || acc == 'hosteler' || acc == 'hostel') {
    return PhotoDeviationCategory.hosteller;
  }
  if (acc == 'day scholar' || acc == 'dayscholar' || acc == 'pg') {
    return PhotoDeviationCategory.dayscholar;
  }

  return PhotoDeviationCategory.neutral;
}

Color? photoRingColorForCategory(PhotoDeviationCategory cat) {
  switch (cat) {
    case PhotoDeviationCategory.unauthorised:
      return const Color(0xFFEF4444);
    case PhotoDeviationCategory.transport:
      return const Color(0xFFEAB308);
    case PhotoDeviationCategory.hosteller:
      return const Color(0xFF3B82F6);
    case PhotoDeviationCategory.dayscholar:
      return const Color(0xFF22C55E);
    case PhotoDeviationCategory.neutral:
      return null;
  }
}

String photoDeviationLabel(PhotoDeviationCategory cat) {
  switch (cat) {
    case PhotoDeviationCategory.unauthorised:
      return 'Unauthorised';
    case PhotoDeviationCategory.transport:
      return 'Transport';
    case PhotoDeviationCategory.hosteller:
      return 'Hosteller';
    case PhotoDeviationCategory.dayscholar:
      return 'Day Scholar';
    case PhotoDeviationCategory.neutral:
      return '';
  }
}

class MatchedIdentity {
  final String personType; // "student" | "staff"
  final String identifier;
  final String name;
  final String initials;
  final String department;
  final String yearRoman;
  final String batch;
  final int? institutionId;
  final String institute;
  final String accommodationType;
  final String? hostelName;
  final String? roomNumber;
  final String? transportationType;
  final String? boardingPoint;
  final String? routeNumber;
  final String? vehicleNumber;
  final String? residentialAddress;
  final String? designation;
  final String? photoUrl;
  final String? classCode;
  final int similarityPct;

  const MatchedIdentity({
    required this.personType,
    required this.identifier,
    required this.name,
    required this.initials,
    required this.department,
    this.yearRoman = '',
    this.batch = '',
    this.institutionId,
    required this.institute,
    this.accommodationType = 'Day Scholar',
    this.hostelName,
    this.roomNumber,
    this.transportationType,
    this.boardingPoint,
    this.routeNumber,
    this.vehicleNumber,
    this.residentialAddress,
    this.designation,
    this.photoUrl,
    this.classCode,
    this.similarityPct = 0,
  });

  bool get isStaff => personType.toLowerCase() == 'staff';

  static String _normalizeAccommodation(String? rawResidence) {
    final lower = (rawResidence ?? '').trim().toLowerCase();
    if (lower == 'pg') return 'PG';
    if (lower.contains('hostel')) return 'Hosteller';
    return 'Day Scholar';
  }

  static String _deriveInitials(String? rawInitials, String name) {
    final clean = (rawInitials ?? '').trim();
    if (clean.isNotEmpty) return clean;
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .map((e) => e[0].toUpperCase())
        .toList();
    return parts.isNotEmpty ? parts.take(2).join() : 'ST';
  }

  String get studentClass {
    if ((classCode ?? '').trim().isNotEmpty) return classCode!.trim();
    final dept = department.trim();
    final reg = identifier.toUpperCase();
    String deptCode = 'GEN';
    if (RegExp(r'information technology|\bit\b', caseSensitive: false).hasMatch(dept)) {
      deptCode = 'IT';
    } else if (RegExp(r'computer science|\bcse\b', caseSensitive: false).hasMatch(dept)) {
      deptCode = 'CSE';
    } else if (RegExp(r'electronics|\bece\b', caseSensitive: false).hasMatch(dept)) {
      deptCode = 'ECE';
    } else if (RegExp(r'medicine|surgery|\bmbbs\b', caseSensitive: false).hasMatch(dept)) {
      deptCode = 'MED';
    } else if (RegExp(r'laboratory|technology|\bmlt\b|\bahs\b', caseSensitive: false).hasMatch(dept)) {
      deptCode = 'MLT';
    } else if (RegExp(r'mechanical|\bmech\b', caseSensitive: false).hasMatch(dept)) {
      deptCode = 'MECH';
    } else if (RegExp(r'nursing', caseSensitive: false).hasMatch(dept)) {
      deptCode = 'NUR';
    } else if (RegExp(r'physiotherapy|\bbpt\b', caseSensitive: false).hasMatch(dept)) {
      deptCode = 'BPT';
    } else {
      final m = RegExp(r'^[0-9]{2}([A-Za-z]+)').firstMatch(reg);
      if (m != null && m.group(1) != null) {
        deptCode = m.group(1)!.toUpperCase();
      } else if (dept.length >= 2) {
        deptCode = dept.substring(0, dept.length >= 3 ? 3 : dept.length).toUpperCase();
      }
    }
    final cleanYear = yearRoman.replaceAll(RegExp(r'year', caseSensitive: false), '').trim();
    return cleanYear.isNotEmpty ? '$cleanYear $deptCode' : deptCode;
  }

  factory MatchedIdentity.fromApiJson(Map<String, dynamic> mp, {int similarityPct = 0}) {
    final instId = mp['institution_id'] is int
        ? mp['institution_id'] as int
        : int.tryParse('${mp['institution_id'] ?? ''}');
    final name = (mp['name'] ?? '').toString();
    final acc = _normalizeAccommodation(mp['residence_type']?.toString());
    final rawTransport = mp['transportation_type']?.toString();
    final route = mp['bus_route']?.toString();
    final boarding = mp['bus_boarding_point']?.toString();
    final vehicle = mp['vehicle_number']?.toString();
    String? effectiveTransport;
    if (acc == 'Day Scholar') {
      if (rawTransport != null && rawTransport.trim().isNotEmpty) {
        effectiveTransport = rawTransport.trim();
      } else if (vehicle != null && vehicle.trim().isNotEmpty) {
        effectiveTransport = 'Own Vehicle';
      } else if ((route != null && route.trim().isNotEmpty) ||
          (boarding != null && boarding.trim().isNotEmpty)) {
        effectiveTransport = 'College Bus';
      }
    }
    final simRaw = mp['similarity_score'];
    final derivedSim = similarityPct > 0
        ? similarityPct
        : simRaw is num
            ? (simRaw * 100).round()
            : 0;

    return MatchedIdentity(
      personType: (mp['person_type'] ?? 'student').toString(),
      identifier: (mp['identifier'] ?? mp['register_number'] ?? '').toString(),
      name: name,
      initials: _deriveInitials(mp['initials']?.toString(), name),
      department: (mp['department'] ?? '').toString(),
      yearRoman: (mp['year_roman'] ?? '').toString(),
      batch: (mp['batch'] ?? '').toString(),
      institutionId: instId,
      institute: normalizeInstitutionName(
        mp['institution_name']?.toString(),
        fallback: institutionNameFromId(instId),
      ),
      accommodationType: acc,
      hostelName: acc == 'Hosteller' ? mp['hostel_name']?.toString() : null,
      roomNumber: acc == 'Hosteller' ? mp['room_number']?.toString() : null,
      transportationType: effectiveTransport,
      boardingPoint: acc == 'Day Scholar' ? boarding : null,
      routeNumber: acc == 'Day Scholar' ? route : null,
      vehicleNumber: acc == 'Day Scholar' ? vehicle : null,
      designation: mp['designation']?.toString(),
      photoUrl: mp['photo_url']?.toString(),
      similarityPct: derivedSim,
    );
  }

  MatchedIdentity mergeStudentRecord(Map<String, dynamic> data) {
    final acc = _normalizeAccommodation(data['residence_type']?.toString() ?? accommodationType);
    final rawTransport = data['transportation_type']?.toString();
    final route = data['bus_route']?.toString();
    final boarding = data['bus_boarding_point']?.toString();
    final vehicle = data['vehicle_number']?.toString();
    String? nextTransport;
    if (acc == 'Day Scholar') {
      if (rawTransport != null && rawTransport.trim().isNotEmpty) {
        nextTransport = rawTransport.trim();
      } else if (vehicle != null && vehicle.trim().isNotEmpty) {
        nextTransport = 'Own Vehicle';
      } else if ((route != null && route.trim().isNotEmpty) ||
          (boarding != null && boarding.trim().isNotEmpty)) {
        nextTransport = 'College Bus';
      } else {
        nextTransport = transportationType;
      }
    }

    return MatchedIdentity(
      personType: personType,
      identifier: identifier,
      name: (data['name']?.toString().trim().isNotEmpty ?? false)
          ? data['name'].toString()
          : name,
      initials: initials,
      department: (data['department']?.toString().trim().isNotEmpty ?? false)
          ? data['department'].toString()
          : department,
      yearRoman: (data['year_roman']?.toString().trim().isNotEmpty ?? false)
          ? data['year_roman'].toString()
          : yearRoman,
      batch: (data['batch']?.toString().trim().isNotEmpty ?? false)
          ? data['batch'].toString()
          : batch,
      institutionId: institutionId,
      institute: (data['institution_name']?.toString().trim().isNotEmpty ?? false)
          ? normalizeInstitutionName(data['institution_name']?.toString())
          : institute,
      accommodationType: acc,
      hostelName: acc == 'Hosteller' ? (data['hostel_name']?.toString() ?? hostelName) : null,
      roomNumber: acc == 'Hosteller' ? (data['room_number']?.toString() ?? roomNumber) : null,
      transportationType: nextTransport,
      boardingPoint: acc == 'Day Scholar' ? (boarding ?? boardingPoint) : null,
      routeNumber: acc == 'Day Scholar' ? (route ?? routeNumber) : null,
      vehicleNumber: acc == 'Day Scholar' ? (vehicle ?? vehicleNumber) : null,
      residentialAddress: acc == 'Day Scholar'
          ? (data['residential_address']?.toString() ?? data['local_address']?.toString() ?? residentialAddress)
          : null,
      designation: designation,
      photoUrl: photoUrl,
      classCode: data['class_code']?.toString() ?? classCode,
      similarityPct: similarityPct,
    );
  }
}

class FaceVerificationOutcome {
  final bool isUnusableCapture;
  final bool isAuthorized;
  final bool verificationRequired;
  final int similarityPct;
  final MatchedIdentity? matchedPerson;
  final String? logId;
  final String? snapshotUrl;
  final String message;
  final String capturedImageDataUrl;
  final bool verifiedViaRegister;

  const FaceVerificationOutcome({
    required this.isUnusableCapture,
    required this.isAuthorized,
    required this.verificationRequired,
    required this.similarityPct,
    this.matchedPerson,
    this.logId,
    this.snapshotUrl,
    required this.message,
    required this.capturedImageDataUrl,
    this.verifiedViaRegister = false,
  });

  factory FaceVerificationOutcome.fromVerifyResponse(
    Map<String, dynamic> data, {
    required String capturedImageDataUrl,
    bool verifiedViaRegister = false,
  }) {
    final msg = (data['message'] ?? '').toString();
    final lowerMsg = msg.toLowerCase();
    final simRaw = data['similarity_score'];
    final simPct = simRaw is num ? (simRaw.clamp(0.0, 1.0) * 100).round() : 0;

    final livenessDetails = data['liveness_details'];
    String? livenessError;
    if (livenessDetails is Map && livenessDetails['checks'] is Map) {
      livenessError = livenessDetails['checks']['error']?.toString();
    }

    final verStatus = (data['verification_status'] ?? '').toString();
    final isFaceNotMatched = lowerMsg.contains('not matched') ||
        lowerMsg.contains('unrecognized') ||
        lowerMsg.contains('unrecognised') ||
        lowerMsg.contains('unauthorized') ||
        lowerMsg.contains('unauthorised') ||
        verStatus == 'Unauthorized';

    final isUnusable = !isFaceNotMatched &&
        (verStatus == 'Capture Error' ||
            livenessError == 'Invalid image' ||
            lowerMsg.contains('multiple faces') ||
            lowerMsg.contains('no face detected') ||
            lowerMsg.contains('no human face') ||
            (data['success'] == false && data['is_recognized'] == null));

    final mpRaw = data['matched_person'];
    final matched = mpRaw is Map<String, dynamic>
        ? MatchedIdentity.fromApiJson(mpRaw, similarityPct: simPct)
        : null;

    final isAuth = !isUnusable &&
        data['is_recognized'] == true &&
        matched != null &&
        verStatus == 'Authorized' &&
        (verifiedViaRegister || simPct >= kFaceMatchAuthThreshold);

    final requiresRegister = !isUnusable &&
        !isAuth &&
        matched != null &&
        matched.identifier.trim().isNotEmpty &&
        (verStatus == 'Flagged' ||
            (simPct >= kFaceMatchMinVerifyThreshold &&
                simPct < kFaceMatchAuthThreshold &&
                verStatus != 'Unauthorized'));

    return FaceVerificationOutcome(
      isUnusableCapture: isUnusable,
      isAuthorized: isAuth,
      verificationRequired: requiresRegister,
      similarityPct: simPct,
      matchedPerson: matched,
      logId: data['log_id']?.toString(),
      snapshotUrl: data['snapshot_url']?.toString(),
      message: msg,
      capturedImageDataUrl: capturedImageDataUrl,
      verifiedViaRegister: verifiedViaRegister,
    );
  }
}

class ReportHistoryEntry {
  final int id;
  final String reportId;
  final String actionType;
  final String actorName;
  final String actorRole;
  final String? actorIdentifier;
  final String comments;
  final String newStatus;
  final String actionTimestamp;

  const ReportHistoryEntry({
    required this.id,
    required this.reportId,
    required this.actionType,
    required this.actorName,
    required this.actorRole,
    this.actorIdentifier,
    required this.comments,
    required this.newStatus,
    required this.actionTimestamp,
  });

  factory ReportHistoryEntry.fromJson(Map<String, dynamic> json) {
    return ReportHistoryEntry(
      id: json['id'] is int ? json['id'] as int : int.tryParse('${json['id'] ?? 0}') ?? 0,
      reportId: (json['report_id'] ?? '').toString(),
      actionType: (json['action_type'] ?? '').toString(),
      actorName: (json['actor_name'] ?? '').toString(),
      actorRole: (json['actor_role'] ?? '').toString(),
      actorIdentifier: json['actor_identifier']?.toString(),
      comments: (json['comments'] ?? '').toString(),
      newStatus: (json['new_status'] ?? '').toString(),
      actionTimestamp: (json['action_timestamp'] ?? '').toString(),
    );
  }
}

class SecurityReportModel {
  final int id;
  final String reportId;
  final String classification; // "AUTHORISED" | "UNAUTHORISED"
  final String personName;
  final String mobileNumber;
  final String? registerNumber;
  final Map<String, dynamic> authorisationDetails;
  final String locationBlock;
  final String securityComments;
  final String? proofPhoto;
  final String? voiceNote;
  final String reportedByName;
  final String reportedByRole;
  final String? reportedByIdentifier;
  final String status; // PENDING REVIEW | ESCALATED TO CSO | ACTION TAKEN | REVOKED
  final String? maintenanceComments;
  final String? maintenanceByName;
  final String? maintenanceById;
  final String? maintenanceAt;
  final String? supervisorComments;
  final String? supervisorName;
  final String? supervisorId;
  final String? escalatedAt;
  final String? csoComments;
  final String? csoName;
  final String? csoId;
  final String? actionTakenAt;
  final String? revocationReason;
  final String? revokedByName;
  final String? revokedByRole;
  final String? revokedAt;
  final String? institutionName;
  final String createdAt;
  final List<ReportHistoryEntry> history;

  const SecurityReportModel({
    required this.id,
    required this.reportId,
    required this.classification,
    required this.personName,
    required this.mobileNumber,
    this.registerNumber,
    this.authorisationDetails = const {},
    required this.locationBlock,
    required this.securityComments,
    this.proofPhoto,
    this.voiceNote,
    required this.reportedByName,
    required this.reportedByRole,
    this.reportedByIdentifier,
    required this.status,
    this.maintenanceComments,
    this.maintenanceByName,
    this.maintenanceById,
    this.maintenanceAt,
    this.supervisorComments,
    this.supervisorName,
    this.supervisorId,
    this.escalatedAt,
    this.csoComments,
    this.csoName,
    this.csoId,
    this.actionTakenAt,
    this.revocationReason,
    this.revokedByName,
    this.revokedByRole,
    this.revokedAt,
    this.institutionName,
    required this.createdAt,
    this.history = const [],
  });

  bool get isMisbehave => classification == 'AUTHORISED';
  bool get isClosed => status == 'ACTION TAKEN' || status == 'REVOKED';

  String? get rawScanPhoto {
    final scan = authorisationDetails['scan_photo']?.toString();
    if (scan != null && scan.trim().isNotEmpty) return scan;
    final photoUrl = authorisationDetails['photo_url']?.toString();
    if (photoUrl != null && photoUrl.trim().isNotEmpty) return photoUrl;
    if (proofPhoto != null && proofPhoto!.trim().isNotEmpty) return proofPhoto;
    return null;
  }

  String resolvedScanPhotoSync({String? origin}) {
    final raw = rawScanPhoto;
    return ApiService.resolveMediaUrlSync(raw, origin: origin);
  }

  factory SecurityReportModel.fromJson(Map<String, dynamic> json) {
    final authRaw = json['authorisation_details'];
    final historyRaw = json['history'];
    return SecurityReportModel(
      id: json['id'] is int ? json['id'] as int : int.tryParse('${json['id'] ?? 0}') ?? 0,
      reportId: (json['report_id'] ?? '').toString(),
      classification: (json['classification'] ?? 'UNAUTHORISED').toString(),
      personName: (json['person_name'] ?? 'External Visitor').toString(),
      mobileNumber: (json['mobile_number'] ?? '').toString(),
      registerNumber: json['register_number']?.toString(),
      authorisationDetails:
          authRaw is Map<String, dynamic> ? authRaw : const <String, dynamic>{},
      locationBlock: (json['location_block'] ?? 'Main Gate').toString(),
      securityComments: (json['security_comments'] ?? '').toString(),
      proofPhoto: json['proof_photo']?.toString(),
      voiceNote: json['voice_note']?.toString(),
      reportedByName: (json['reported_by_name'] ?? '').toString(),
      reportedByRole: (json['reported_by_role'] ?? '').toString(),
      reportedByIdentifier: json['reported_by_identifier']?.toString(),
      status: (json['status'] ?? 'PENDING REVIEW').toString(),
      maintenanceComments: json['maintenance_comments']?.toString(),
      maintenanceByName: json['maintenance_by_name']?.toString(),
      maintenanceById: json['maintenance_by_id']?.toString(),
      maintenanceAt: json['maintenance_at']?.toString(),
      supervisorComments: json['supervisor_comments']?.toString(),
      supervisorName: json['supervisor_name']?.toString(),
      supervisorId: json['supervisor_id']?.toString(),
      escalatedAt: json['escalated_at']?.toString(),
      csoComments: json['cso_comments']?.toString(),
      csoName: json['cso_name']?.toString(),
      csoId: json['cso_id']?.toString(),
      actionTakenAt: json['action_taken_at']?.toString(),
      revocationReason: json['revocation_reason']?.toString(),
      revokedByName: json['revoked_by_name']?.toString(),
      revokedByRole: json['revoked_by_role']?.toString(),
      revokedAt: json['revoked_at']?.toString(),
      institutionName: json['institution_name']?.toString(),
      createdAt: (json['created_at'] ?? '').toString(),
      history: historyRaw is List
          ? historyRaw
              .whereType<Map<String, dynamic>>()
              .map(ReportHistoryEntry.fromJson)
              .toList()
          : const [],
    );
  }
}

class AccessAlertItem {
  final int? id;
  final String recordIdentifier;
  final String personType;
  final String name;
  final String identifierValue;
  final String? phoneNumber;
  final String locationBlock;
  final String guardName;
  final String verificationStatus;
  final String reviewStatus;
  final String flagReason;
  final String? snapshotUrl;
  final String? proofPhoto;
  final String? voiceNote;
  final String? institutionName;
  final String timestamp;
  final List<Map<String, dynamic>> reviewActions;

  const AccessAlertItem({
    this.id,
    required this.recordIdentifier,
    required this.personType,
    required this.name,
    required this.identifierValue,
    this.phoneNumber,
    required this.locationBlock,
    required this.guardName,
    required this.verificationStatus,
    required this.reviewStatus,
    required this.flagReason,
    this.snapshotUrl,
    this.proofPhoto,
    this.voiceNote,
    this.institutionName,
    required this.timestamp,
    this.reviewActions = const [],
  });

  bool get isPending => reviewStatus == 'Pending Verification';

  String? get rawPhoto =>
      (snapshotUrl != null && snapshotUrl!.trim().isNotEmpty)
          ? snapshotUrl
          : (proofPhoto != null && proofPhoto!.trim().isNotEmpty ? proofPhoto : null);

  factory AccessAlertItem.fromJson(Map<String, dynamic> json) {
    final actionsRaw = json['review_actions'];
    return AccessAlertItem(
      id: json['id'] is int ? json['id'] as int : int.tryParse('${json['id'] ?? ''}'),
      recordIdentifier: (json['record_identifier'] ?? json['id'] ?? '').toString(),
      personType: (json['person_type'] ?? 'Unauthorized').toString(),
      name: (json['name'] ?? 'External Visitor').toString(),
      identifierValue: (json['identifier_value'] ?? '').toString(),
      phoneNumber: json['phone_number']?.toString(),
      locationBlock: (json['location_block'] ?? 'Main Gate').toString(),
      guardName: (json['guard_name'] ?? 'Security Officer').toString(),
      verificationStatus: (json['verification_status'] ?? 'Unauthorized').toString(),
      reviewStatus: (json['review_status'] ?? 'Pending Verification').toString(),
      flagReason: (json['flag_reason'] ?? '').toString(),
      snapshotUrl: json['snapshot_url']?.toString(),
      proofPhoto: json['proof_photo']?.toString(),
      voiceNote: json['voice_note']?.toString(),
      institutionName: json['institution_name']?.toString(),
      timestamp: (json['timestamp'] ?? '').toString(),
      reviewActions: actionsRaw is List
          ? actionsRaw.whereType<Map<String, dynamic>>().toList()
          : const [],
    );
  }
}

String formatDisplayTimestamp(String? rawIso) {
  if (rawIso == null || rawIso.trim().isEmpty) return '—';
  var cleaned = rawIso.trim();
  if (!cleaned.contains('T')) cleaned = cleaned.replaceAll(' ', 'T');
  final hasZone = RegExp(r'(Z|[+-]\d{2}:?\d{2})$', caseSensitive: false).hasMatch(cleaned);
  final isoForParse = hasZone ? cleaned : '${cleaned}Z';
  final parsed = DateTime.tryParse(isoForParse);
  if (parsed == null) return rawIso.trim();
  final local = parsed.toLocal();
  final months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final h = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final ampm = local.hour >= 12 ? 'PM' : 'AM';
  final min = local.minute.toString().padLeft(2, '0');
  return '${months[local.month - 1]} ${local.day.toString().padLeft(2, '0')}, ${local.year}, ${h.toString().padLeft(2, '0')}:$min $ampm';
}

class AssignedGuardModel {
  final int id;
  final String guardCode;
  final String name;
  final String phone;
  final String institution;
  final String currentGate;
  final String shiftName;
  final String shiftStart;
  final String shiftEnd;
  final String status;
  final bool isActive;

  const AssignedGuardModel({
    required this.id,
    required this.guardCode,
    required this.name,
    required this.phone,
    required this.institution,
    required this.currentGate,
    required this.shiftName,
    required this.shiftStart,
    required this.shiftEnd,
    required this.status,
    required this.isActive,
  });

  bool get isOnDuty {
    if (!isActive) return false;
    final low = status.trim().toLowerCase();
    return low != 'off duty' && low != 'inactive';
  }

  factory AssignedGuardModel.fromJson(Map<String, dynamic> json) {
    final activeFlag = json['is_active'] != false;
    final rawStatus = (json['status'] ?? (activeFlag ? 'On Duty' : 'Off Duty')).toString();
    return AssignedGuardModel(
      id: json['id'] is int ? json['id'] as int : int.tryParse('${json['id'] ?? 0}') ?? 0,
      guardCode: (json['guard_code'] ?? '').toString(),
      name: (json['name'] ?? 'Security Officer').toString(),
      phone: (json['phone'] ?? '').toString(),
      institution: (json['institution'] ?? kDefaultInstitution).toString(),
      currentGate: (json['current_gate'] ?? 'Main Gate').toString(),
      shiftName: (json['shift_name'] ?? 'General Shift').toString(),
      shiftStart: (json['shift_start'] ?? '').toString(),
      shiftEnd: (json['shift_end'] ?? '').toString(),
      status: activeFlag ? rawStatus : 'Off Duty',
      isActive: activeFlag,
    );
  }
}

class WorklogScanSummaryModel {
  final String officerName;
  final int authorized;
  final int unauthorized;
  final int misbehaviors;
  final int scans;

  const WorklogScanSummaryModel({
    required this.officerName,
    required this.authorized,
    required this.unauthorized,
    required this.misbehaviors,
    required this.scans,
  });

  factory WorklogScanSummaryModel.fromJson(Map<String, dynamic> json) {
    final auth = json['authorized'] is int ? json['authorized'] as int : int.tryParse('${json['authorized'] ?? 0}') ?? 0;
    final unauth = json['unauthorized'] is int ? json['unauthorized'] as int : int.tryParse('${json['unauthorized'] ?? 0}') ?? 0;
    final mis = json['misbehaviors'] is int ? json['misbehaviors'] as int : int.tryParse('${json['misbehaviors'] ?? 0}') ?? 0;
    final total = json['scans'] is int ? json['scans'] as int : (auth + unauth + mis);
    return WorklogScanSummaryModel(
      officerName: (json['officer_name'] ?? '').toString(),
      authorized: auth,
      unauthorized: unauth,
      misbehaviors: mis,
      scans: total,
    );
  }
}
