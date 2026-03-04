import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 语音识别状态
class VoiceState {
  final bool isListening;
  final String currentText;
  final bool hasPermission;

  const VoiceState({
    required this.isListening,
    required this.currentText,
    required this.hasPermission,
  });

  VoiceState copyWith({
    bool? isListening,
    String? currentText,
    bool? hasPermission,
  }) {
    return VoiceState(
      isListening: isListening ?? this.isListening,
      currentText: currentText ?? this.currentText,
      hasPermission: hasPermission ?? this.hasPermission,
    );
  }
}

class VoiceRecorderNotifier extends Notifier<VoiceState> {
  static const _channel = MethodChannel('aurora.notes/speech');

  @override
  VoiceState build() {
    // Receive partial result callbacks pushed from the Swift side.
    _channel.setMethodCallHandler(_handleCallback);
    return const VoiceState(
      isListening: false,
      currentText: '',
      hasPermission: false,
    );
  }

  Future<void> _handleCallback(MethodCall call) async {
    if (call.method == 'onPartialResult') {
      final text = (call.arguments as Map?)?.cast<String, dynamic>()['text'] as String? ?? '';
      state = state.copyWith(currentText: text);
    }
  }

  Future<void> startListening() async {
    try {
      await _channel.invokeMethod<void>('startListening');
      state = state.copyWith(isListening: true, currentText: '');
    } catch (e) {
      // Android 暂未实现语音识别，MissingPluginException 静默忽略
      debugPrint('[STT] startListening not available: $e');
    }
  }

  /// Stops recording and returns the final transcription text and audio file path.
  Future<({String text, String audioPath})> stopListening() async {
    try {
      final result = await _channel.invokeMethod<Object>('stopListening');
      state = state.copyWith(isListening: false);
      final map = (result as Map?)?.cast<String, dynamic>();
      return (
        text: map?['text'] as String? ?? '',
        audioPath: map?['audioPath'] as String? ?? '',
      );
    } catch (e) {
      // Android 暂未实现语音识别，MissingPluginException 静默忽略
      debugPrint('[STT] stopListening not available: $e');
      state = state.copyWith(isListening: false);
      return (text: '', audioPath: '');
    }
  }

  void cancel() {
    _channel.invokeMethod<void>('stopListening').ignore();
    state = state.copyWith(isListening: false, currentText: '');
  }
}

final voiceRecorderProvider =
    NotifierProvider<VoiceRecorderNotifier, VoiceState>(VoiceRecorderNotifier.new);
