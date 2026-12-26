import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../l10n/app_strings.dart';
import '../models/security_models.dart';
import '../services/api_service.dart';
import '../services/auth_session_service.dart';
import '../services/location_service.dart';
import '../widgets/app_button.dart';
import '../widgets/proof_photo_picker.dart';
import '../widgets/report_widgets.dart';
import '../widgets/status_badge.dart';
import '../widgets/top_bar.dart';
import '../widgets/voice_comment_field.dart';
import '../widgets/voice_note_recorder.dart';

typedef UnauthorizedFormSubmitter = Future<Map<String, dynamic>> Function({
  required String name,
  String? phoneNumber,
  required String locationBlock,
  required String guardName,
  String? notes,
  String? imageBase64,
  String? proofPhoto,
  String? voiceNote,
  String? logId,
});

class UnauthorizedFormScreen extends StatefulWidget {
  final String role;
  final UserSession? session;
  final String? capturedPhoto;
  final String? logId;
  final VoidCallback onBack;
  final VoidCallback onSuccess;
  final VoidCallback? onScanNext;
  final UnauthorizedFormSubmitter? customSubmitter;

  const UnauthorizedFormScreen({
    Key? key,
    this.role = 'security',
    this.session,
    this.capturedPhoto,
    this.logId,
    required this.onBack,
    required this.onSuccess,
    this.onScanNext,
    this.customSubmitter,
  }) : super(key: key);

  @override
  State<UnauthorizedFormScreen> createState() => _UnauthorizedFormScreenState();
}

class _UnauthorizedFormScreenState extends State<UnauthorizedFormScreen> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _purposeController = TextEditingController();
  final _notesController = TextEditingController();

  String _selectedLocation = 'Main Campus';
  List<String> _locations = List<String>.from(kDefaultCampusLocations);
  String? _voiceNote;
  String? _proofPhoto;
  bool _isLoading = false;
  bool _submitted = false;
  String? _phoneError;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final initialLoc = LocationService.instance.resolveDefaultCampusLocation(
      widget.session,
      role: widget.role,
    );
    _locations = <String>{
      initialLoc,
      ...kDefaultCampusLocations,
    }.toList();
    _selectedLocation = initialLoc;
    _initLocation();
  }

  Future<void> _initLocation() async {
    final loc = await LocationService.instance.captureCurrentLocation(
      session: widget.session,
      role: widget.role,
    );
    final options = await LocationService.instance.fetchCampusLocations(
      primaryLocation: loc.locationLabel,
    );
    if (!mounted) return;
    setState(() {
      _locations = options;
      _selectedLocation = options.contains(loc.locationLabel)
          ? loc.locationLabel
          : (options.isNotEmpty ? options.first : loc.locationLabel);
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _purposeController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  bool _isValidPhoneNumber(String phone) {
    final cleaned = phone.trim().replaceAll(RegExp(r'[\s\-()]'), '');
    if (cleaned.isEmpty) return true;
    final indianRegex = RegExp(r'^(\+91|91|0)?[6-9]\d{9}$');
    final intlRegex = RegExp(r'^\+[1-9]\d{6,14}$');
    final genericRegex = RegExp(r'^\d{10,15}$');
    return indianRegex.hasMatch(cleaned) ||
        intlRegex.hasMatch(cleaned) ||
        genericRegex.hasMatch(cleaned);
  }

  Future<void> _submitUnauthorizedEvent() async {
    if (_isLoading) return;
    final trimmedPhone = _phoneController.text.trim();
    if (trimmedPhone.isNotEmpty && !_isValidPhoneNumber(trimmedPhone)) {
      setState(() {
        _phoneError = AppStrings.tr(
          'Please enter a valid phone number (e.g. +91 9876543210 or 9876543210).',
          'சரியான தொலைபேசி எண்ணை உள்ளிடவும் (எ.கா. +91 9876543210 அல்லது 9876543210).',
        );
      });
      return;
    }

    setState(() {
      _phoneError = null;
      _errorMessage = null;
      _isLoading = true;
    });

    try {
      final purpose = _purposeController.text.trim();
      final notes = _notesController.text.trim();
      final combinedNotes = [
        if (purpose.isNotEmpty) 'Purpose of Visit: $purpose',
        if (notes.isNotEmpty) notes,
      ].join(' · ');

      final guardName = (widget.session?.fullName ?? '').trim().isNotEmpty
          ? widget.session!.fullName.trim()
          : (widget.role == 'supervisor' ? 'Campus Supervisor' : 'Security Officer');
      final personName = _nameController.text.trim().isNotEmpty
          ? _nameController.text.trim()
          : 'External Visitor';

      if (widget.customSubmitter != null) {
        await widget.customSubmitter!(
          name: personName,
          phoneNumber: trimmedPhone.isNotEmpty ? trimmedPhone : null,
          locationBlock: _selectedLocation,
          guardName: guardName,
          notes: combinedNotes.isNotEmpty ? combinedNotes : null,
          imageBase64: (widget.capturedPhoto ?? '').trim().isNotEmpty
              ? widget.capturedPhoto
              : null,
          proofPhoto: _proofPhoto,
          voiceNote: _voiceNote,
          logId: widget.logId,
        );
      } else {
        await ApiService.recordUnauthorizedAccess(
          name: personName,
          phoneNumber: trimmedPhone.isNotEmpty ? trimmedPhone : null,
          locationBlock: _selectedLocation,
          guardName: guardName,
          notes: combinedNotes.isNotEmpty ? combinedNotes : null,
          imageBase64: (widget.capturedPhoto ?? '').trim().isNotEmpty
              ? widget.capturedPhoto
              : null,
          proofPhoto: _proofPhoto,
          voiceNote: _voiceNote,
          logId: widget.logId,
        );
      }

      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _submitted = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_submitted) {
      return _buildSuccessView();
    }

    final notesLabel = widget.role == 'supervisor'
        ? AppStrings.tr('Supervisor notes', 'மேற்பார்வையாளர் குறிப்புகள்')
        : AppStrings.tr('Security notes', 'பாதுகாப்பு குறிப்புகள்');
    final isAuditRole = widget.role == 'supervisor' || widget.role == 'cso';

    return Scaffold(
      appBar: TopBar(
        title: AppStrings.tr('Unauthorized person', 'அனுமதியற்ற நபர்'),
        subtitle: AppStrings.tr('Record security event', 'பாதுகாப்பு நிகழ்வைப் பதிவு செய்க'),
        onBack: widget.onBack,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if ((widget.capturedPhoto ?? '').trim().isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(14),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.line),
                ),
                child: Row(
                  children: [
                    ResolvedNetworkOrMemoryImage(
                      source: widget.capturedPhoto,
                      width: 68,
                      height: 82,
                      borderRadius: 12,
                      ringColor: photoRingColorForCategory(PhotoDeviationCategory.unauthorised),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          StatusBadge(
                            tone: StatusTone.red,
                            label: AppStrings.tr('Unauthorised Attempt', 'அனுமதியற்ற முயற்சி'),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            AppStrings.tr('Live Camera Snapshot', 'நேரலை கேமரா படம்'),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: StatusBadge(
                tone: StatusTone.amber,
                label: isAuditRole
                    ? AppStrings.tr('RECORDING IN AUDIT LOG', 'தணிக்கைப் பதிவில் சேமிக்கப்படுகிறது')
                    : AppStrings.tr('CSO WILL BE NOTIFIED', 'CSO-க்குத் தெரிவிக்கப்படும்'),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              AppStrings.tr('Record event details', 'நிகழ்வு விவரங்களைப் பதிவு செய்க'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.text),
            ),
            const SizedBox(height: 3),
            Text(
              isAuditRole
                  ? AppStrings.tr(
                      'Review the captured event before recording in the campus audit log.',
                      'வளாக தணிக்கைப் பதிவில் சேமிக்கும் முன் நிகழ்வைச் சரிபார்க்கவும்.',
                    )
                  : AppStrings.tr(
                      'Review the captured event before notifying the CSO.',
                      'CSO-க்குத் தெரிவிக்கும் முன் நிகழ்வைச் சரிபார்க்கவும்.',
                    ),
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
            const SizedBox(height: 14),

            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.role != 'security') ...[
                    Text(
                      AppStrings.tr('Full Name', 'முழுப் பெயர்'),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF45546B),
                      ),
                    ),
                    const SizedBox(height: 5),
                    VoiceCommentField(
                      fieldId: 'unauthorized_fullname_${widget.role}',
                      controller: _nameController,
                      maxLines: 1,
                      hintText: AppStrings.tr('Enter name if available', 'பெயர் தெரிந்தால் உள்ளிடவும்'),
                    ),
                    const SizedBox(height: 12),

                    Text(
                      AppStrings.tr('Phone Number', 'தொலைபேசி எண்'),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF45546B),
                      ),
                    ),
                    const SizedBox(height: 5),
                    TextField(
                      key: const ValueKey('unauthorized_phone_input'),
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      onChanged: (_) {
                        if (_phoneError != null) {
                          setState(() => _phoneError = null);
                        }
                      },
                      style: const TextStyle(fontSize: 12),
                      decoration: InputDecoration(
                        hintText: AppStrings.tr('Enter phone number', 'தொலைபேசி எண்ணை உள்ளிடவும்'),
                        hintStyle: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(11),
                          borderSide: const BorderSide(color: AppColors.line),
                        ),
                      ),
                    ),
                    if (_phoneError != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        _phoneError!,
                        style: const TextStyle(color: AppColors.redText, fontSize: 11),
                      ),
                    ],
                    const SizedBox(height: 12),
                  ],

                  Text(
                    AppStrings.tr('Purpose of Visit', 'வருகைக்கான நோக்கம்'),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF45546B),
                    ),
                  ),
                  const SizedBox(height: 5),
                  VoiceCommentField(
                    fieldId: 'unauthorized_purpose_${widget.role}',
                    controller: _purposeController,
                    maxLines: 1,
                    hintText: AppStrings.tr('Enter purpose of visit', 'வருகைக்கான நோக்கத்தை உள்ளிடவும்'),
                  ),
                  const SizedBox(height: 12),

                  Text(
                    AppStrings.tr('Location', 'இடம்'),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF45546B),
                    ),
                  ),
                  const SizedBox(height: 5),
                  DropdownButtonFormField<String>(
                    value: _locations.contains(_selectedLocation)
                        ? _selectedLocation
                        : _locations.first,
                    isExpanded: true,
                    style: const TextStyle(fontSize: 12, color: AppColors.text),
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(11),
                        borderSide: const BorderSide(color: AppColors.line),
                      ),
                    ),
                    items: _locations
                        .map(
                          (loc) => DropdownMenuItem(
                            value: loc,
                            child: Text(
                              AppStrings.translateGate(loc),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: _isLoading
                        ? null
                        : (val) => setState(() => _selectedLocation = val ?? _selectedLocation),
                  ),
                  const SizedBox(height: 12),

                  Text(
                    notesLabel,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF45546B),
                    ),
                  ),
                  const SizedBox(height: 5),
                  VoiceCommentField(
                    fieldId: 'unauthorized_security_notes',
                    controller: _notesController,
                    maxLines: 3,
                    hintText: AppStrings.tr('Optional operational notes', 'விருப்ப செயல்பாட்டு குறிப்புகள்'),
                  ),
                  const SizedBox(height: 12),

                  VoiceNoteRecorder(
                    value: _voiceNote,
                    onChangeValue: (next) => setState(() => _voiceNote = next),
                    disabled: _isLoading,
                  ),
                  const SizedBox(height: 12),

                  ProofPhotoPicker(
                    photo: _proofPhoto,
                    onChangePhoto: (next) => setState(() => _proofPhoto = next),
                    disabled: _isLoading,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            if (_errorMessage != null) ...[
              Container(
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: AppColors.redBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFF0C7CA)),
                ),
                child: Text(
                  _errorMessage!,
                  style: const TextStyle(color: AppColors.redText, fontSize: 11.5),
                ),
              ),
            ],

            AppButton(
              key: const ValueKey('unauthorized_form_submit_btn'),
              text: AppStrings.tr('Submit', 'சமர்ப்பி'),
              variant: ButtonVariant.danger,
              onPressed: _submitUnauthorizedEvent,
              isLoading: _isLoading,
              icon: const Icon(Icons.shield_outlined, size: 17, color: AppColors.redText),
            ),
            const SizedBox(height: 8),
            AppButton(
              text: AppStrings.tr('Cancel', 'ரத்து செய்'),
              variant: ButtonVariant.secondary,
              onPressed: _isLoading ? null : widget.onBack,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuccessView() {
    return Scaffold(
      appBar: TopBar(
        title: AppStrings.tr('Unauthorized event recorded', 'அனுமதியற்ற நிகழ்வு பதிவு செய்யப்பட்டது'),
        subtitle: AppStrings.tr('UNAUTHORIZED EVENT LOGGED', 'அனுமதியற்ற நிகழ்வு பதிவு செய்யப்பட்டது'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 78,
                height: 78,
                decoration: BoxDecoration(
                  color: AppColors.amberBg,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFECD29F), width: 2),
                ),
                child: const Icon(Icons.shield_outlined, color: AppColors.amber, size: 38),
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: StatusBadge(
                tone: StatusTone.amber,
                label: AppStrings.tr('UNAUTHORIZED EVENT LOGGED', 'அனுமதியற்ற நிகழ்வு பதிவு செய்யப்பட்டது'),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              AppStrings.tr('Unauthorized event recorded', 'அனுமதியற்ற நிகழ்வு பதிவு செய்யப்பட்டது'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.text, fontSize: 19, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              AppStrings.tr(
                'The captured image, location, time, contact number, and officer notes were saved directly to the campus audit log.',
                'பதிவு செய்யப்பட்ட படம், இடம், நேரம், தொடர்பு எண் மற்றும் அதிகாரி குறிப்புகள் வளாக தணிக்கைப் பதிவில் நேரடியாகச் சேமிக்கப்பட்டன.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5),
            ),
            if ((_voiceNote ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: 16),
              VoiceNotePlayerCard(
                source: _voiceNote!,
                title: AppStrings.tr('Shared Voice Note', 'பகிரப்பட்ட குரல் குறிப்பு'),
              ),
            ],
            const SizedBox(height: 26),
            AppButton(
              text: AppStrings.tr('Scan next person', 'அடுத்த நபரை ஸ்கேன் செய்'),
              onPressed: widget.onScanNext ?? widget.onSuccess,
              icon: const Icon(Icons.qr_code_scanner, size: 17, color: Colors.white),
            ),
            const SizedBox(height: 10),
            AppButton(
              text: AppStrings.tr('Return home', 'முகப்புக்குத் திரும்பு'),
              variant: ButtonVariant.secondary,
              onPressed: widget.onSuccess,
            ),
          ],
        ),
      ),
    );
  }
}
