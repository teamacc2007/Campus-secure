import 'dart:convert';
import 'package:camera/camera.dart';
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
      final perm = await Permission.camera.request();
      if (!perm.isGranted && !perm.isLimited) {
        if (!mounted) return;
        setState(() {
          _cameraInitializing = false;
          _cameraError = AppStrings.tr(
            'Camera permission denied. Use Upload Photo or grant camera permission.',
            'கேமரா அனுமதி மறுக்கப்பட்டது. படம் பதிவேற்று அல்லது கேமரா அனுமதி வழங்கவும்.',
          );
        });
        return;
      }

      if (_cameras.isEmpty) {
        _cameras = await availableCameras();
      }
      if (_cameras.isEmpty) {
        if (!mounted) return;
        setState(() {
          _cameraInitializing = false;
          _cameraError = AppStrings.tr(
            'Live camera preview unavailable on this device. Use Capture or Upload Photo below.',
            'நேரலை கேமரா முன்னோட்டம் இல்லை. கீழே புகைப்படம் எடுக்கவும் அல்லது பதிவேற்றவும்.',
          );
        });
        return;
      }

      if (_selectedCameraIndex >= _cameras.length) {
        _selectedCameraIndex = 0;
      }

      final controller = CameraController(
        _cameras[_selectedCameraIndex],
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _cameraController = controller;
        _cameraReady = true;
        _cameraInitializing = false;
        _cameraError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cameraInitializing = false;
        _cameraReady = false;
        _cameraError = AppStrings.tr(
          'Live camera preview unavailable. You can still take or upload a photo below.',
          'நேரலை கேமரா தொடங்கவில்லை. கீழே புகைப்படம் எடுக்கலாம் அல்லது பதிவேற்றலாம்.',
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
    } finally {
      if (mounted) {
        setState(() => isScanning = false);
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
      appBar: TopBar(
        title: AppStrings.tr('Face Scan', 'முக ஸ்கேன்'),
        subtitle: '$_activeLocation · ${AppStrings.tr('AI Verification', 'செயற்கை நுண்ணறிவு சரிபார்ப்பு')}',
        onBack: widget.onBack,
      ),
      body: Column(
        children: [
          Expanded(
            child: Container(
              width: double.infinity,
              color: const Color(0xFF091729),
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
                    )
                  else
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _cameraInitializing ? Icons.camera_alt_outlined : Icons.face,
                          size: 72,
                          color: Colors.white.withOpacity(0.28),
                        ),
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 28),
                          child: Text(
                            _cameraInitializing
                                ? AppStrings.tr('Starting camera...', 'கேமரா தொடங்கப்படுகிறது...')
                                : (_cameraError ??
                                    AppStrings.tr(
                                      'Camera ready for photo capture',
                                      'புகைப்படம் எடுக்க கேமரா தயார்',
                                    )),
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Color(0xFFC9DAF3), fontSize: 12),
                          ),
                        ),
                      ],
                    ),

                  // Face oval guide
                  IgnorePointer(
                    child: Container(
                      width: 210,
                      height: 265,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(110),
                        border: Border.all(
                          color: const Color(0xFF58A1FF).withOpacity(0.65),
                          width: 2,
                        ),
                      ),
                    ),
                  ),

                  // Top status & camera controls
                  Positioned(
                    top: 14,
                    left: 14,
                    right: 14,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        StatusBadge(
                          tone: StatusTone.blue,
                          label: _cameraReady
                              ? (isFrontCamera
                                  ? AppStrings.tr('FRONT CAMERA', 'முன்பக்க கேமரா')
                                  : AppStrings.tr('BACK CAMERA', 'பின்பக்க கேமரா'))
                              : AppStrings.tr('CAMERA / UPLOAD READY', 'கேமரா / பதிவேற்றம் தயார்'),
                        ),
                        Row(
                          children: [
                            if (_cameraReady && !isFrontCamera)
                              _camControlBtn(
                                icon: _torchOn ? Icons.flash_on : Icons.flash_off,
                                onTap: _toggleTorch,
                              ),
                            if (_cameras.length > 1) ...[
                              const SizedBox(width: 8),
                              _camControlBtn(
                                icon: Icons.cameraswitch_outlined,
                                onTap: _switchCamera,
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),

                  Positioned(
                    bottom: 18,
                    left: 18,
                    right: 18,
                    child: Column(
                      children: [
                        Text(
                          AppStrings.tr('Position Face Within Frame', 'முகத்தை சட்டத்திற்குள் வைக்கவும்'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          AppStrings.tr(
                            'Ensure single clear face and good lighting',
                            'தெளிவான ஒரு முகம் மற்றும் போதிய வெளிச்சம் இருப்பதை உறுதிசெய்யவும்',
                          ),
                          style: const TextStyle(color: Color(0xFFC9DAF3), fontSize: 10.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: AppColors.line)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
                      ? AppStrings.tr('Verifying face...', 'முகம் சரிபார்க்கப்படுகிறது...')
                      : AppStrings.tr('Scan & Verify', 'ஸ்கேன் செய்து சரிபார்'),
                  onPressed: _captureFromLiveCamera,
                  isLoading: _isScanning,
                  icon: const Icon(Icons.camera_alt_outlined, size: 17, color: Colors.white),
                ),
                const SizedBox(height: 8),
                AppButton(
                  key: const ValueKey('scan_upload_photo_btn'),
                  text: AppStrings.tr('Upload Face Photo', 'முகப் படத்தைப் பதிவேற்று'),
                  variant: ButtonVariant.secondary,
                  onPressed: _isScanning ? null : () => _pickImage(ImageSource.gallery),
                  icon: const Icon(Icons.upload_file_outlined, size: 17, color: AppColors.blue),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _camControlBtn({required IconData icon, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.45),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white.withOpacity(0.25)),
        ),
        child: Icon(icon, color: Colors.white, size: 18),
      ),
    );
  }
}
