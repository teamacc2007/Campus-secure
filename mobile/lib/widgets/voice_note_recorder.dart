import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import '../config/theme.dart';
import '../l10n/app_strings.dart';
import '../services/api_service.dart';

class VoiceNoteRecorder extends StatefulWidget {
  final String? value;
  final ValueChanged<String?> onChangeValue;
  final bool disabled;

  const VoiceNoteRecorder({
    Key? key,
    required this.value,
    required this.onChangeValue,
    this.disabled = false,
  }) : super(key: key);

  @override
  State<VoiceNoteRecorder> createState() => _VoiceNoteRecorderState();
}

class _VoiceNoteRecorderState extends State<VoiceNoteRecorder> {
  AudioRecorder? _recorder;
  bool _recording = false;
  int _elapsedSec = 0;
  String? _errorText;
  Timer? _timer;

  AudioRecorder _ensureRecorder() => _recorder ??= AudioRecorder();

  @override
  void dispose() {
    _timer?.cancel();
    final recorder = _recorder;
    _recorder = null;
    if (recorder != null) {
      try {
        recorder.dispose().ignore();
      } catch (_) {}
    }
    super.dispose();
  }

  Future<void> _startRecording() async {
    if (widget.disabled || _recording) return;
    setState(() => _errorText = null);

    try {
      final recorder = _ensureRecorder();
      bool hasPerm = true;
      if (!kIsWeb) {
        final permStatus = await Permission.microphone.request();
        hasPerm = permStatus.isGranted || await recorder.hasPermission();
      } else {
        hasPerm = await recorder.hasPermission();
      }
      if (!hasPerm) {
        if (!mounted) return;
        setState(() {
          _errorText = AppStrings.tr(
            'Microphone permission denied. Allow mic access to record a voice note.',
            'மைக்ரோஃபோன் அனுமதி மறுக்கப்பட்டது. குரல் குறிப்பைப் பதிவு செய்ய அனுமதி அளிக்கவும்.',
          );
        });
        return;
      }

      final tempDir = await getTemporaryDirectory();
      final filePath =
          '${tempDir.path}/voice_note_${DateTime.now().millisecondsSinceEpoch}.m4a';

      const config = RecordConfig(
        encoder: AudioEncoder.aacLc,
        sampleRate: 44100,
        bitRate: 96000,
        numChannels: 1,
      );

      await recorder.start(config, path: filePath);
      if (!mounted) return;
      setState(() {
        _recording = true;
        _elapsedSec = 0;
      });

      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) {
          t.cancel();
          return;
        }
        if (_elapsedSec + 1 >= 60) {
          _stopRecording();
        } else {
          setState(() => _elapsedSec += 1);
        }
      });
    } catch (_) {
      _timer?.cancel();
      if (!mounted) return;
      setState(() {
        _recording = false;
        _errorText = AppStrings.tr(
          'Unable to access microphone. Check your audio device.',
          'மைக்ரோஃபோனை அணுக முடியவில்லை. ஒலி சாதனத்தைச் சரிபார்க்கவும்.',
        );
      });
    }
  }

  Future<void> _stopRecording() async {
    _timer?.cancel();
    _timer = null;
    try {
      final recorder = _recorder;
      final path = recorder == null ? null : await recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);

      if (path == null || path.isEmpty) {
        setState(() {
          _errorText = AppStrings.tr(
            'No audio was captured. Please try again.',
            'ஒலி எதுவும் பதிவாகவில்லை. மீண்டும் முயற்சிக்கவும்.',
          );
        });
        return;
      }

      final file = File(path);
      if (!await file.exists()) {
        if (!mounted) return;
        setState(() {
          _errorText = AppStrings.tr(
            'No audio was captured. Please try again.',
            'ஒலி எதுவும் பதிவாகவில்லை. மீண்டும் முயற்சிக்கவும்.',
          );
        });
        return;
      }

      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        if (!mounted) return;
        setState(() {
          _errorText = AppStrings.tr(
            'No audio was captured. Please try again.',
            'ஒலி எதுவும் பதிவாகவில்லை. மீண்டும் முயற்சிக்கவும்.',
          );
        });
        return;
      }

      final dataUri = 'data:audio/mp4;base64,${base64Encode(bytes)}';
      if (mounted) {
        widget.onChangeValue(dataUri);
      }
      try {
        await file.delete();
      } catch (_) {}
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _recording = false;
        _errorText = AppStrings.tr(
          'Failed to save voice note recording.',
          'குரல் குறிப்பைச் சேமிக்க முடியவில்லை.',
        );
      });
    }
  }

  String get _formattedTime {
    final min = (_elapsedSec ~/ 60).toString().padLeft(2, '0');
    final sec = (_elapsedSec % 60).toString().padLeft(2, '0');
    return '$min:$sec';
  }

  @override
  Widget build(BuildContext context) {
    final hasValue = widget.value != null && widget.value!.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          AppStrings.tr(
            'Voice Note (Shared with Supervisor & CSO)',
            'குரல் குறிப்பு (மேற்பார்வையாளர் & CSO உடன் பகிரப்படும்)',
          ),
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: Color(0xFF45546B),
          ),
        ),
        const SizedBox(height: 6),
        if (_recording)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF1F2),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: const Color(0xFFF0C7CA)),
            ),
            child: Row(
              children: [
                const Icon(Icons.fiber_manual_record, color: AppColors.red, size: 14),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${AppStrings.tr('Recording', 'பதிவு செய்யப்படுகிறது')} $_formattedTime',
                    style: const TextStyle(
                      color: AppColors.redText,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.red,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    minimumSize: Size.zero,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: widget.disabled ? null : _stopRecording,
                  icon: const Icon(Icons.stop, size: 14),
                  label: Text(
                    AppStrings.tr('Stop', 'நிறுத்து'),
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          )
        else if (hasValue)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                VoiceNotePlayerCard(source: widget.value!, compact: true),
                const SizedBox(height: 8),
                Row(
                  children: [
                    TextButton.icon(
                      onPressed: widget.disabled ? null : _startRecording,
                      icon: const Icon(Icons.refresh, size: 14),
                      label: Text(
                        AppStrings.tr('Re-record', 'மீண்டும் பதிவு செய்'),
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: AppColors.redText),
                      onPressed: widget.disabled ? null : () => widget.onChangeValue(null),
                      icon: const Icon(Icons.delete_outline, size: 14),
                      label: Text(
                        AppStrings.tr('Remove', 'நீக்கு'),
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          )
        else
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.navy,
              backgroundColor: const Color(0xFFF8FAFC),
              side: const BorderSide(color: Color(0xFFD6DFEB)),
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
            ),
            onPressed: widget.disabled ? null : _startRecording,
            icon: const Icon(Icons.mic_none_rounded, size: 17, color: AppColors.blue),
            label: Text(
              AppStrings.tr('Record Voice Note', 'குரல் குறிப்பைப் பதிவு செய்'),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        if (_errorText != null) ...[
          const SizedBox(height: 5),
          Text(
            _errorText!,
            style: const TextStyle(color: AppColors.redText, fontSize: 11, fontWeight: FontWeight.w500),
          ),
        ],
      ],
    );
  }
}

class VoiceNotePlayerCard extends StatefulWidget {
  final String source;
  final String? title;
  final bool compact;

  const VoiceNotePlayerCard({
    Key? key,
    required this.source,
    this.title,
    this.compact = false,
  }) : super(key: key);

  @override
  State<VoiceNotePlayerCard> createState() => _VoiceNotePlayerCardState();
}

class _VoiceNotePlayerCardState extends State<VoiceNotePlayerCard> {
  AudioPlayer? _player;
  bool _isPlaying = false;
  String? _playbackError;
  StreamSubscription<PlayerState>? _sub;

  AudioPlayer _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;
    final created = AudioPlayer();
    _sub = created.onPlayerStateChanged.listen(
      (state) {
        if (!mounted) return;
        setState(() {
          _isPlaying = state == PlayerState.playing;
        });
      },
      onError: (_) {},
    );
    _player = created;
    return created;
  }

  @override
  void dispose() {
    final sub = _sub;
    _sub = null;
    if (sub != null) {
      try {
        sub.cancel().ignore();
      } catch (_) {}
    }
    final player = _player;
    _player = null;
    if (player != null) {
      try {
        player.dispose().ignore();
      } catch (_) {}
    }
    super.dispose();
  }

  Future<void> _togglePlay() async {
    setState(() => _playbackError = null);
    try {
      final player = _ensurePlayer();
      if (_isPlaying) {
        await player.stop();
        return;
      }
      final raw = widget.source.trim();
      if (raw.startsWith('data:audio/') && raw.contains(',')) {
        final b64 = raw.split(',').sublist(1).join(',');
        final bytes = base64Decode(b64);
        await player.play(BytesSource(bytes));
      } else {
        final resolved = await ApiService.resolveMediaUrl(raw);
        if (resolved.startsWith('http://') || resolved.startsWith('https://')) {
          await player.play(UrlSource(resolved));
        } else {
          await player.play(DeviceFileSource(resolved));
        }
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isPlaying = false;
        _playbackError = AppStrings.tr('Unable to play audio clip.', 'ஒலிப் பதிவை இயக்க முடியவில்லை.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: widget.compact ? 6 : 10),
      decoration: BoxDecoration(
        color: AppColors.blueLight,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFC5DBFC)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              InkWell(
                onTap: _togglePlay,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: const BoxDecoration(
                    color: AppColors.blue,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _isPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.title ??
                      (_isPlaying
                          ? AppStrings.tr('Playing Voice Note...', 'குரல் குறிப்பு இயக்கப்படுகிறது...')
                          : AppStrings.tr('Voice Note Attached', 'குரல் குறிப்பு இணைக்கப்பட்டது')),
                  style: const TextStyle(
                    color: AppColors.navy,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Icon(Icons.graphic_eq, size: 18, color: AppColors.blue),
            ],
          ),
          if (_playbackError != null) ...[
            const SizedBox(height: 4),
            Text(
              _playbackError!,
              style: const TextStyle(color: AppColors.redText, fontSize: 10),
            ),
          ],
        ],
      ),
    );
  }
}
