// CaptureBar - 底部灵感捕捉输入栏
import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:aurora_notes/providers/voice_recorder_provider.dart';
import 'package:aurora_notes/providers/inspiration_provider.dart';
import 'package:aurora_notes/theme/app_colors.dart';

class CaptureBar extends ConsumerStatefulWidget {
  const CaptureBar({super.key});

  @override
  ConsumerState<CaptureBar> createState() => _CaptureBarState();
}

class _CaptureBarState extends ConsumerState<CaptureBar>
    with SingleTickerProviderStateMixin {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  bool _isSending = false;
  late AnimationController _glowAnim;

  @override
  void initState() {
    super.initState();
    _glowAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
    
    _controller.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    // 强制触发 build 以切换发送按钮和录音按钮
    setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    _focusNode.dispose();
    _glowAnim.dispose();
    super.dispose();
  }

  Future<void> _submitText(String text) async {
    if (text.isEmpty || _isSending) return;

    setState(() => _isSending = true);
    try {
      await ref.read(inspirationsProvider.notifier).saveInspiration(text);
      _controller.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('保存失败: $e'), backgroundColor: Colors.red.shade800),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
        _focusNode.requestFocus();
      }
    }
  }

  void _submit() {
    _submitText(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final voiceState = ref.watch(voiceRecorderProvider);
    final isTextEmpty = _controller.text.trim().isEmpty;
    final c = AppColors.of(context);

    return AnimatedBuilder(
      animation: _glowAnim,
      builder: (context, child) {
        return Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          decoration: BoxDecoration(
            color: c.card.withAlpha(230),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: Color.lerp(c.border, c.accentGlow, _glowAnim.value * 0.3)!,
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: c.accentGlow.withAlpha(
                  voiceState.isListening ? 100 : (30 + _glowAnim.value * 20).toInt(),
                ),
                blurRadius: voiceState.isListening ? 24 : 12,
                spreadRadius: voiceState.isListening ? 4 : 1,
              ),
            ],
          ),
          child: Row(
            children: [
              // 状态图标
              Padding(
                padding: const EdgeInsets.only(left: 16),
                child: voiceState.isListening
                    ? Icon(Icons.mic, color: c.error, size: 20)
                    : Icon(Icons.auto_awesome, color: c.accent, size: 20),
              ),
              // 输入框 / 录音预览
              Expanded(
                child: voiceState.isListening
                    ? Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                        child: Text(
                          voiceState.currentText.isEmpty
                              ? '聆听中...'
                              : voiceState.currentText,
                          style: TextStyle(
                            color: c.error,
                            fontSize: 14,
                            fontStyle: FontStyle.italic,
                          ),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      )
                    : TextField(
                        controller: _controller,
                        focusNode: _focusNode,
                        style: TextStyle(color: c.textPrimary, fontSize: 14),
                        decoration: InputDecoration(
                          hintText: '点亮一颗星星…',
                          hintStyle: TextStyle(color: c.textMuted, fontSize: 14),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                        ),
                        maxLines: 3,
                        minLines: 1,
                        onSubmitted: (_) => _submit(),
                      ),
              ),
              // 按钮区：文本非空时显示发送，否则显示麦克风
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _isSending
                    ? Padding(
                        padding: const EdgeInsets.all(14.0),
                        child: SizedBox(
                          width: 18, height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2, color: c.accent,
                          ),
                        ),
                      )
                    : (!isTextEmpty
                        ? IconButton(
                            icon: const Icon(Icons.north_east, size: 20),
                            color: c.accent,
                            onPressed: _submit,
                            tooltip: '点亮',
                          )
                        : Platform.isAndroid || Platform.isIOS
                            ? const SizedBox.shrink()
                            : GestureDetector(
                            onLongPressStart: (_) async {
                              await ref.read(voiceRecorderProvider.notifier).startListening();
                            },
                            onLongPressEnd: (_) async {
                              final messenger = ScaffoldMessenger.of(context);
                              final result = await ref
                                  .read(voiceRecorderProvider.notifier)
                                  .stopListening();
                              if (result.text.isNotEmpty) {
                                await ref
                                    .read(inspirationsProvider.notifier)
                                    .saveVoiceInspiration(result.text, result.audioPath);
                              } else if (mounted) {
                                messenger.showSnackBar(
                                  const SnackBar(content: Text('未识别到语音，请重试')),
                                );
                              }
                            },
                            onLongPressCancel: () {
                              ref.read(voiceRecorderProvider.notifier).cancel();
                            },
                            child: IconButton(
                              icon: const Icon(Icons.mic_none, size: 20),
                              color: voiceState.isListening ? c.error : c.textMuted,
                              onPressed: () async {
                                await ref.read(voiceRecorderProvider.notifier).startListening();
                                await Future.delayed(const Duration(milliseconds: 200));
                                await ref.read(voiceRecorderProvider.notifier).stopListening();
                              },
                              tooltip: '长按录音，松开识别',
                            ),
                          )),
              ),
            ],
          ),
        );
      },
    );
  }
}
