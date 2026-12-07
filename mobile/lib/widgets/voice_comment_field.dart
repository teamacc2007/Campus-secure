import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../l10n/app_strings.dart';
import '../services/language_service.dart';
import '../services/voice_speech_service.dart';

class VoiceCommentField extends StatefulWidget {
  final String fieldId;
  final TextEditingController controller;
  final int maxLines;
  final String hintText;
  final double borderRadius;
  final EdgeInsets contentPadding;
  final Color borderColor;
  final VoiceSpeechService? speechService;

  const VoiceCommentField({
    Key? key,
    required this.fieldId,
    required this.controller,
    this.maxLines = 3,
    required this.hintText,
    this.borderRadius = 11,
    this.contentPadding = const EdgeInsets.all(12),
    this.borderColor = AppColors.line,
    this.speechService,
  }) : super(key: key);

  @override
  State<VoiceCommentField> createState() => _VoiceCommentFieldState();
}

class _VoiceCommentFieldState extends State<VoiceCommentField> {
  late SpeechLanguage _speechLanguage;
  String _baseTextSnapshot = '';

  VoiceSpeechService get _service => widget.speechService ?? VoiceSpeechService.instance;

  @override
  void initState() {
    super.initState();
    _speechLanguage = LanguageService.instance.isTamil
        ? SpeechLanguage.tamil
        : SpeechLanguage.english;
  }

  @override
  void dispose() {
    _service.stopForField(widget.fieldId);
    super.dispose();
  }

  Future<void> _toggleMic() async {
    if (_service.isFieldListening(widget.fieldId)) {
      await _service.stopListening();
      return;
    }

    _baseTextSnapshot = widget.controller.text;
    await _service.startListening(
      fieldId: widget.fieldId,
      language: _speechLanguage,
      onResult: (words, isFinal) {
        if (!mounted) return;
        final merged = mergeDictatedText(_baseTextSnapshot, words);
        widget.controller.value = TextEditingValue(
          text: merged,
          selection: TextSelection.collapsed(offset: merged.length),
        );
        if (isFinal) {
          _baseTextSnapshot = merged;
        }
      },
      onStopped: () {
        if (mounted) {
          _baseTextSnapshot = widget.controller.text;
        }
      },
    );
  }

  Future<void> _switchSpeechLanguage(SpeechLanguage nextLang) async {
    if (_speechLanguage == nextLang) return;
    final wasListening = _service.isFieldListening(widget.fieldId);
    if (wasListening) {
      await _service.stopListening();
    }
    setState(() {
      _speechLanguage = nextLang;
    });
    _service.clearError(widget.fieldId);
    if (wasListening) {
      await _toggleMic();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_service, LanguageService.instance]),
      builder: (context, _) {
        final isListening = _service.isFieldListening(widget.fieldId);
        final error = _service.errorForField(widget.fieldId);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              children: [
                TextField(
                  controller: widget.controller,
                  maxLines: widget.maxLines,
                  style: const TextStyle(fontSize: 12),
                  onChanged: (_) {
                    if (error != null) {
                      _service.clearError(widget.fieldId);
                    }
                  },
                  decoration: InputDecoration(
                    hintText: widget.hintText,
                    hintStyle: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                    contentPadding: EdgeInsets.fromLTRB(
                      widget.contentPadding.left,
                      widget.contentPadding.top,
                      96,
                      widget.contentPadding.bottom,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(widget.borderRadius),
                      borderSide: BorderSide(
                        color: isListening ? AppColors.red : widget.borderColor,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(widget.borderRadius),
                      borderSide: BorderSide(
                        color: isListening ? AppColors.red : widget.borderColor,
                        width: isListening ? 1.5 : 1.0,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(widget.borderRadius),
                      borderSide: BorderSide(
                        color: isListening ? AppColors.red : AppColors.blue,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _SpeechLocaleChip(
                        language: _speechLanguage,
                        onSelect: _switchSpeechLanguage,
                      ),
                      const SizedBox(width: 4),
                      Tooltip(
                        message: isListening
                            ? AppStrings.tr('Stop voice input', 'குரல் பதிவை நிறுத்து')
                            : AppStrings.tr(
                                'Speak in Tamil or English',
                                'தமிழ் அல்லது ஆங்கிலத்தில் பேசவும்',
                              ),
                        child: InkWell(
                          key: ValueKey('mic_btn_${widget.fieldId}'),
                          onTap: _toggleMic,
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            width: 30,
                            height: 28,
                            decoration: BoxDecoration(
                              color: isListening ? AppColors.red : AppColors.blueLight,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isListening
                                    ? AppColors.red
                                    : AppColors.blue.withOpacity(0.25),
                              ),
                            ),
                            child: Icon(
                              isListening ? Icons.stop_rounded : Icons.mic_none_rounded,
                              size: 16,
                              color: isListening ? Colors.white : AppColors.blue,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (isListening) ...[
              const SizedBox(height: 5),
              Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: AppColors.red,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _speechLanguage == SpeechLanguage.tamil
                          ? AppStrings.tr(
                              'Listening in Tamil (ta-IN)... Tap Stop when done.',
                              'தமிழில் கேட்கிறது (ta-IN)... முடிந்ததும் நிறுத்தவும்.',
                            )
                          : AppStrings.tr(
                              'Listening in English (en-IN)... Tap Stop when done.',
                              'ஆங்கிலத்தில் கேட்கிறது (en-IN)... முடிந்ததும் நிறுத்தவும்.',
                            ),
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: AppColors.redText,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 5),
              Text(
                VoiceSpeechService.localizedError(error),
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: AppColors.redText,
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _SpeechLocaleChip extends StatelessWidget {
  final SpeechLanguage language;
  final ValueChanged<SpeechLanguage> onSelect;

  const _SpeechLocaleChip({
    required this.language,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final isTamil = language == SpeechLanguage.tamil;
    return Tooltip(
      message: AppStrings.tr(
        'Switch voice input language (Tamil / English)',
        'குரல் உள்ளீட்டு மொழியை மாற்றவும் (தமிழ் / ஆங்கிலம்)',
      ),
      child: InkWell(
        onTap: () => onSelect(isTamil ? SpeechLanguage.english : SpeechLanguage.tamil),
        borderRadius: BorderRadius.circular(7),
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: const Color(0xFFF3F6FA),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: AppColors.line),
          ),
          alignment: Alignment.center,
          child: Text(
            language.shortLabel,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
        ),
      ),
    );
  }
}
