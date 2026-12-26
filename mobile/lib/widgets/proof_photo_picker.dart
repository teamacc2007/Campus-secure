import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../config/theme.dart';
import '../l10n/app_strings.dart';

class ProofPhotoPicker extends StatefulWidget {
  final String? photo;
  final ValueChanged<String?> onChangePhoto;
  final String? label;
  final bool disabled;

  const ProofPhotoPicker({
    Key? key,
    required this.photo,
    required this.onChangePhoto,
    this.label,
    this.disabled = false,
  }) : super(key: key);

  @override
  State<ProofPhotoPicker> createState() => _ProofPhotoPickerState();
}

class _ProofPhotoPickerState extends State<ProofPhotoPicker> {
  final ImagePicker _picker = ImagePicker();
  String? _errorText;
  bool _picking = false;

  Future<void> _pickImage(ImageSource source) async {
    if (widget.disabled || _picking) return;
    setState(() {
      _picking = true;
      _errorText = null;
    });
    try {
      final picked = await _picker.pickImage(
        source: source,
        preferredCameraDevice: CameraDevice.rear,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty) return;
      final ext = picked.name.toLowerCase().endsWith('.png') ? 'png' : 'jpeg';
      final dataUrl = 'data:image/$ext;base64,${base64Encode(bytes)}';
      if (mounted) {
        widget.onChangePhoto(dataUrl);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorText = AppStrings.tr(
            'Unable to access photo. Check camera or gallery permissions.',
            'படத்தை அணுக முடியவில்லை. கேமரா அல்லது கேலரி அனுமதிகளைச் சரிபார்க்கவும்.',
          );
        });
      }
    } finally {
      if (mounted) {
        setState(() => _picking = false);
      }
    }
  }

  Uint8List? _decodePreviewBytes(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    if (raw.startsWith('data:image/') && raw.contains(',')) {
      try {
        return base64Decode(raw.split(',').sublist(1).join(','));
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final hasPhoto = widget.photo != null && widget.photo!.trim().isNotEmpty;
    final previewBytes = _decodePreviewBytes(widget.photo);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.label ??
              AppStrings.tr(
                'Photo Attachment (Upload or Take Photo)',
                'புகைப்பட இணைப்பு (பதிவேற்று அல்லது புகைப்படம் எடு)',
              ),
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: Color(0xFF45546B),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.navy,
                  side: const BorderSide(color: Color(0xFFD6DFEB)),
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                ),
                onPressed: (widget.disabled || _picking)
                    ? null
                    : () => _pickImage(ImageSource.gallery),
                icon: const Icon(Icons.add_photo_alternate_outlined, size: 16),
                label: Text(
                  AppStrings.tr('Upload Photo', 'படம் பதிவேற்று'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.navy,
                  side: const BorderSide(color: Color(0xFFD6DFEB)),
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                ),
                onPressed: (widget.disabled || _picking)
                    ? null
                    : () => _pickImage(ImageSource.camera),
                icon: const Icon(Icons.camera_alt_outlined, size: 16),
                label: Text(
                  AppStrings.tr('Take Photo', 'புகைப்படம் எடு'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
        if (_errorText != null) ...[
          const SizedBox(height: 5),
          Text(
            _errorText!,
            style: const TextStyle(color: AppColors.redText, fontSize: 11),
          ),
        ],
        if (hasPhoto) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.line),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: previewBytes != null
                      ? Image.memory(
                          previewBytes,
                          width: 50,
                          height: 50,
                          fit: BoxFit.cover,
                        )
                      : Container(
                          width: 50,
                          height: 50,
                          color: AppColors.grayBg,
                          child: const Icon(Icons.image, color: AppColors.gray),
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    AppStrings.tr('Photo attached', 'புகைப்படம் இணைக்கப்பட்டது'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: AppColors.redText),
                  onPressed: widget.disabled ? null : () => widget.onChangePhoto(null),
                  child: Text(
                    AppStrings.tr('Remove', 'நீக்கு'),
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
