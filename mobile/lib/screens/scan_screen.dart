import 'dart:convert';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import '../config/theme.dart';
import '../l10n/app_strings.dart';
import '../models/security_models.dart';
import '../services/api_service.dart';
import '../services/auth_session_service.dart';
import '../services/location_service.dart';
import '../widgets/app_button.dart';
import '../widgets/status_badge.dart';
import '../widgets/top_bar.dart';

typedef VerifyFaceHandler = Future<FaceVerificationOutcome> Function({
  required String imageDataUrl,
  required String locationBlock,
  required String guardName,
});

class ScanScreen extends StatefulWidget {
  final String role;
  final UserSession? session;
  final VoidCallback onBack;
  final ValueChanged<FaceVerificationOutcome> onOutcome;
  final VerifyFaceHandler? verifyHandler;

  const ScanScreen({
    Key? key,
    required this.role,
    this.session,
    required this.onBack,
    required this.onOutcome,
    this.verifyHandler,
  }) : super(key: key);

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> with WidgetsBindingObserver {
  CameraController? _cameraController;
  List<CameraDescription> _cameras = const [];
  int _selectedCameraIndex = 0;
  bool _cameraReady = false;
  bool _cameraInitializing = false;
  bool _torchOn = false;
  bool _isScanning = false;
  String? _cameraError;
  String? _scanError;
  String _activeLocation = 'Gate 1 Main Entrance';

  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _activeLocation = LocationService.instance.resolveDefaultCampusLocation(
      widget.session,
      role: widget.role,
    );
    _initLocationAndCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disposeCamera();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      _disposeCamera();
    } else if (state == AppLifecycleState.resumed) {
      _initCamera();
    }
  }

  Future<void> _initLocationAndCamera() async {
    final captured = await LocationService.instance.captureCurrentLocation(
      session: widget.session,
      role: widget.role,
    );
    if (mounted) {
      setState(() => _activeLocation = captured.locationLabel);
    }
    await _initCamera();
  }

  Future<void> _disposeCamera() async {
    final old = _cameraController;
    _cameraController = null;
    if (mounted) {
      setState(() {
        _cameraReady = false;
        _torchOn = false;
      });
    }
    if (old != null) {
      try {
        await old.dispose();
      } catch (_) {}
    }
  }

  Future<void> _initCamera() async {
    if (_cameraInitializing) return;
    setState(() {
      _cameraInitializing = true;
      _cameraError = null;
    });
    try {
      if (!kIsWeb) {
        final perm = await Permission.camera.request();
        if (!perm.isGranted && !perm.isLimited) {
          if (!mounted) return;
          setState(() {
            _cameraInitializing = false;
            _cameraError = AppStrings.tr(
              'Camera permission denied. Please grant camera permission in settings.',
              'கேமரா அனுமதி மறுக்கப்பட்டது. அமைப்புகளில் கேமரா அனுமதி வழங்கவும்.',
            );
          });
          return;
        }
      }

      if (_cameras.isEmpty) {
        _cameras = await availableCameras();
        if (_cameras.isNotEmpty) {
          final backIdx = _cameras.indexWhere((c) => c.lensDirection == CameraLensDirection.back);
          _selectedCameraIndex = backIdx != -1 ? backIdx : 0;
        }
      }
      if (_cameras.isEmpty) {
        if (!mounted) return;
        setState(() {
          _cameraInitializing = false;
          _cameraError = AppStrings.tr(
            'Live camera unavailable on this device.',
            'இந்த சாதனத்தில் நேரலை கேமரா இல்லை.',
          );
        });
        return;
      }

      if (_selectedCameraIndex >= _cameras.length) {
        _selectedCameraIndex = 0;
      }

      final activeCam = _cameras[_selectedCameraIndex];
      final controller = CameraController(
        activeCam,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      bool torchActive = false;
      if (activeCam.lensDirection == CameraLensDirection.back && !kIsWeb) {
        try {
          await controller.setFlashMode(FlashMode.torch);
          torchActive = true;
        } catch (_) {
          torchActive = false;
        }
      }
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _cameraController = controller;
        _cameraReady = true;
        _cameraInitializing = false;
        _torchOn = torchActive;
        _cameraError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cameraInitializing = false;
        _cameraReady = false;
        _cameraError = AppStrings.tr(
          'Live camera could not start. Please allow camera access and try again.',
          'நேரலை கேமரா தொடங்கவில்லை. கேமரா அனுமதியை இயக்கி மீண்டும் முயற்சிக்கவும்.',
        );
      });
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _isScanning) return;
    await _disposeCamera();
    _selectedCameraIndex = (_selectedCameraIndex + 1) % _cameras.length;
    await _initCamera();
  }

  Future<void> _toggleTorch() async {
    final controller = _cameraController;
    if (controller == null || !_cameraReady) return;
    if (_cameras.isNotEmpty &&
        _cameras[_selectedCameraIndex].lensDirection == CameraLensDirection.front) {
      return;
    }
    try {
      final next = !_torchOn;
      await controller.setFlashMode(next ? FlashMode.torch : FlashMode.off);
      if (mounted) {
        setState(() => _torchOn = next);
      }
    } catch (_) {}
  }

  Future<void> _captureFromLiveCamera() async {
    if (_isScanning) return;
    if (_cameraController != null && _cameraReady) {
      setState(() {
        _isScanning = true;
        _scanError = null;
      });
      try {
        final file = await _cameraController!.takePicture();
        final bytes = await file.readAsBytes();
        final dataUrl = 'data:image/jpeg;base64,${base64Encode(bytes)}';
        await _verifyImageDataUrl(dataUrl);
      } catch (e) {
        if (mounted) {
          setState(() {
            _isScanning = false;
            _scanError = e.toString().replaceFirst('Exception: ', '');
          });
        }
      }
      return;
    }

    await _pickImage(ImageSource.camera);
  }

  Future<void> _pickImage(ImageSource source) async {
    if (_isScanning) return;
    setState(() => _scanError = null);
    try {
      final picked = await _picker.pickImage(
        source: source,
        preferredCameraDevice:
            source == ImageSource.camera ? CameraDevice.front : CameraDevice.rear,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 90,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty) return;
      final ext = picked.name.toLowerCase().endsWith('.png') ? 'png' : 'jpeg';
      final dataUrl = 'data:image/$ext;base64,${base64Encode(bytes)}';
      setState(() => _isScanning = true);
      await _verifyImageDataUrl(dataUrl);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isScanning = false;
          _scanError = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  Future<void> _verifyImageDataUrl(String dataUrl) async {
    final locInfo = await LocationService.instance.captureCurrentLocation(
      session: widget.session,
      role: widget.role,
    );
    final locationBlock = locInfo.locationLabel;
    final guardName = (widget.session?.fullName ?? '').trim().isNotEmpty
        ? widget.session!.fullName.trim()
        : (widget.role == 'supervisor' ? 'Campus Supervisor' : 'Security Officer');

    try {
      final outcome = widget.verifyHandler != null
          ? await widget.verifyHandler!(
              imageDataUrl: dataUrl,
              locationBlock: locationBlock,
              guardName: guardName,
            )
          : FaceVerificationOutcome.fromVerifyResponse(
              await ApiService.verifyFace(
                imageBase64: dataUrl,
                locationBlock: locationBlock,
                guardName: guardName,
              ),
              capturedImageDataUrl: dataUrl,
            );

      if (!mounted) return;
      setState(() => _isScanning = false);

      if (outcome.isUnusableCapture) {
        setState(() {
          _scanError = outcome.message.trim().isNotEmpty
              ? outcome.message
              : AppStrings.tr(
                  'Unable to capture a usable face. Ensure only one clear face is visible and try again.',
                  'பயனுள்ள முகப் படத்தைப் பிடிக்க முடியவில்லை. தெளிவான ஒரு முகம் மட்டும் தெரியும்படி மீண்டும் முயற்சிக்கவும்.',
                );
        });
        return;
      }

      widget.onOutcome(outcome);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isScanning = false;
        _scanError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isFrontCamera = _cameras.isNotEmpty &&
        _selectedCameraIndex < _cameras.length &&
        _cameras[_selectedCameraIndex].lensDirection == CameraLensDirection.front;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: TopBar(
        title: AppStrings.tr('Face verification', 'முக சரிபார்ப்பு'),
        subtitle: '$_activeLocation · ${widget.session?.institutionName.trim().isNotEmpty == true ? widget.session!.institutionName.trim() : kDefaultInstitution}',
        onBack: widget.onBack,
      ),
      body: Column(
        children: [
          // Exact React .camera-view (dark radial gradient, grid, oval guide with 4 glowing corners, labeled floating pills)
          Expanded(
            flex: 6,
            child: Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -0.4),
                  radius: 1.1,
                  colors: [Color(0xFF52667B), Color(0xFF24384F), Color(0xFF091729)],
                  stops: [0.0, 0.38, 0.78],
                ),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (_cameraReady && _cameraController != null)
                    Positioned.fill(
                      child: FittedBox(
                        fit: BoxFit.cover,
                        child: SizedBox(
                          width: _cameraController!.value.previewSize?.height ?? 720,
                          height: _cameraController!.value.previewSize?.width ?? 960,
                          child: CameraPreview(_cameraController!),
                        ),
                      ),
                    ),

                  // Subtle 38px grid overlay (.camera-noise)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(painter: _ScannerGridPainter()),
                    ),
                  ),

                  // Face oval guide (.face-guide) with 4 glowing #58A1FF corner brackets
                  IgnorePointer(
                    child: Container(
                      width: 218,
                      height: 274,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(109),
                        border: Border.all(
                          color: _isScanning
                              ? const Color(0x8C58A1FF)
                              : Colors.white.withOpacity(0.18),
                          width: 1.2,
                        ),
                        boxShadow: _isScanning
                            ? const [BoxShadow(color: Color(0x474796FD), blurRadius: 28)]
                            : null,
                      ),
                      child: Stack(
                        children: [
                          if (!_cameraReady)
                            Center(
                              child: Icon(
                                _cameraInitializing ? Icons.camera_alt_outlined : Icons.face,
                                size: 84,
                                color: Colors.white.withOpacity(0.18),
                              ),
                            ),
                          // 4 Glowing Blue Corners
                          _cornerBracket(top: 10, left: -1, topBorder: true, leftBorder: true),
                          _cornerBracket(top: 10, right: -1, topBorder: true, rightBorder: true),
                          _cornerBracket(bottom: 10, right: -1, bottomBorder: true, rightBorder: true),
                          _cornerBracket(bottom: 10, left: -1, bottomBorder: true, leftBorder: true),
                          if (_isScanning)
                            Positioned(
                              left: 0,
                              right: 0,
                              top: 135,
                              child: Container(
                                height: 3,
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [Colors.transparent, Color(0xFF38BDF8), Color(0xFF2563EB), Color(0xFF38BDF8), Colors.transparent],
                                  ),
                                  boxShadow: [BoxShadow(color: Color(0xFF38BDF8), blurRadius: 14, spreadRadius: 2)],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                  // Top centered Status badge (exact match to React)
                  Positioned(
                    top: 15,
                    child: StatusBadge(
                      tone: _isScanning
                          ? StatusTone.blue
                          : (_cameraReady ? StatusTone.green : StatusTone.amber),
                      label: _isScanning
                          ? AppStrings.tr('Scanning', 'ஸ்கேன் ஆகிறது')
                          : (_cameraReady
                              ? AppStrings.tr('Live Camera', 'நேரலை கேமரா')
                              : AppStrings.tr('Starting camera', 'கேமரா தொடக்கம்')),
                    ),
                  ),

                  // Guidance text below oval
                  Positioned(
                    bottom: 62,
                    left: 18,
                    right: 18,
                    child: Column(
                      children: [
                        Text(
                          _cameraError ??
                              AppStrings.tr('Position face inside the frame', 'முகத்தை சட்டத்திற்குள் வைக்கவும்'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            shadows: [Shadow(color: Color(0x99000000), blurRadius: 4, offset: Offset(0, 1))],
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          AppStrings.tr(
                            'Keep face centered · Hold steady',
                            'முகத்தை நடுவில் வைத்து அசையாமல் இருக்கவும்',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Color(0xFFB9C7D7), fontSize: 10),
                        ),
                      ],
                    ),
                  ),

                  // Exact React .camera-floating-controls (bottom-right labeled pills)
                  Positioned(
                    right: 14,
                    bottom: 14,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _camControlPill(
                          icon: (_torchOn && !isFrontCamera) ? Icons.flashlight_on : Icons.flashlight_off,
                          label: (_torchOn && !isFrontCamera)
                              ? AppStrings.tr('Flash ON', 'ஃப்ளாஷ் ON')
                              : AppStrings.tr('Flash OFF', 'ஃப்ளாஷ் OFF'),
                          active: _torchOn && !isFrontCamera,
                          enabled: _cameraReady && !isFrontCamera && !_isScanning,
                          onTap: _toggleTorch,
                        ),
                        const SizedBox(width: 8),
                        _camControlPill(
                          icon: Icons.cameraswitch_outlined,
                          label: isFrontCamera
                              ? AppStrings.tr('Back Cam', 'பின் கேமரா')
                              : AppStrings.tr('Front Cam', 'முன் கேமரா'),
                          active: false,
                          enabled: !_isScanning && _cameras.length > 1,
                          onTap: _switchCamera,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Exact React .scan-panel
          Container(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: AppColors.line)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  AppStrings.tr('BIOMETRIC FACE SCAN', 'பயோமெட்ரிக் முக ஸ்கேன்'),
                  style: const TextStyle(
                    color: AppColors.blue,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 10),
                if (_scanError != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: AppColors.redBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFF0C7CA)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded, color: AppColors.redText, size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _scanError!,
                            style: const TextStyle(color: AppColors.redText, fontSize: 11.5, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                AppButton(
                  key: const ValueKey('scan_capture_verify_btn'),
                  text: _isScanning
                      ? AppStrings.tr('Analyzing face biometrics…', 'முக பயோமெட்ரிக் ஆய்வு செய்யப்படுகிறது…')
                      : AppStrings.tr('Scan face with live camera', 'நேரலை கேமராவில் முகத்தை ஸ்கேன் செய்'),
                  onPressed: _captureFromLiveCamera,
                  isLoading: _isScanning,
                  icon: const Icon(Icons.center_focus_strong_outlined, size: 18, color: Colors.white),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _cornerBracket({
    double? top,
    double? bottom,
    double? left,
    double? right,
    bool topBorder = false,
    bool bottomBorder = false,
    bool leftBorder = false,
    bool rightBorder = false,
  }) {
    const side = BorderSide(color: Color(0xFF58A1FF), width: 3);
    return Positioned(
      top: top,
      bottom: bottom,
      left: left,
      right: right,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          border: Border(
            top: topBorder ? side : BorderSide.none,
            bottom: bottomBorder ? side : BorderSide.none,
            left: leftBorder ? side : BorderSide.none,
            right: rightBorder ? side : BorderSide.none,
          ),
          borderRadius: BorderRadius.only(
            topLeft: (topBorder && leftBorder) ? const Radius.circular(20) : Radius.zero,
            topRight: (topBorder && rightBorder) ? const Radius.circular(20) : Radius.zero,
            bottomLeft: (bottomBorder && leftBorder) ? const Radius.circular(20) : Radius.zero,
            bottomRight: (bottomBorder && rightBorder) ? const Radius.circular(20) : Radius.zero,
          ),
        ),
      ),
    );
  }

  Widget _camControlPill({
    required IconData icon,
    required String label,
    required bool active,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: active ? const Color(0xF0FACC15) : const Color(0xB8091729),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: active ? const Color(0xFFFDE047) : Colors.white.withOpacity(0.24),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: active ? const Color(0xFF091729) : Colors.white),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: active ? const Color(0xFF091729) : Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScannerGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.03)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 38) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += 38) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
