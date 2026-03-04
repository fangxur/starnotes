// 灵感详情面板 - 点击星点后弹出的侧边详情（桌面）或底部浮层（移动端）
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:aurora_notes/providers/inspiration_provider.dart';
import 'package:aurora_notes/providers/star_chart_provider.dart';
import 'package:aurora_notes/providers/persona_provider.dart';
import 'package:aurora_notes/services/gemini_service.dart';
import 'package:aurora_notes/src/rust/api/resonance.dart' as rust;
import 'package:aurora_notes/theme/app_colors.dart';

class InspirationDetailPanel extends ConsumerWidget {
  const InspirationDetailPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedId = ref.watch(starChartProvider).selectedId;
    if (selectedId == null) return const SizedBox.shrink();

    final keyAsync = ref.watch(encryptionKeyProvider);

    return keyAsync.when(
      data: (keyB64) => _DetailContent(id: selectedId, keyB64: keyB64),
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
    );
  }
}

class _DetailContent extends ConsumerStatefulWidget {
  final int id;
  final String keyB64;

  const _DetailContent({required this.id, required this.keyB64});

  @override
  ConsumerState<_DetailContent> createState() => _DetailContentState();
}

class _DetailContentState extends ConsumerState<_DetailContent> {
  String _content = '';
  String _timestamp = '';
  String _audioPath = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _DetailContent old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) _load();
  }

  String _formatTimestamp(String iso) {
    try {
      final dt = DateTime.parse(iso).toLocal();
      return '${dt.year}-'
          '${dt.month.toString().padLeft(2, '0')}-'
          '${dt.day.toString().padLeft(2, '0')} '
          '${dt.hour.toString().padLeft(2, '0')}:'
          '${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return iso;
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final ins =
          await rust.getInspirationById(id: widget.id, keyB64: widget.keyB64);
      if (mounted) {
        setState(() {
          _content = ins.content;
          _timestamp = ins.timestamp;
          _audioPath = ins.audioPath;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _content = '加载失败: $e';
          _loading = false;
        });
      }
    }
  }

  Future<void> _delete() async {
    final c = AppColors.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.card,
        title: Text('确认删除',
            style: TextStyle(color: c.textPrimary)),
        content: Text('这颗星将从你的宇宙中永久消失。',
            style: TextStyle(color: c.textSecondary)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('取消',
                style: TextStyle(color: c.accent)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('删除',
                style: TextStyle(color: c.error)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref.read(inspirationsProvider.notifier).deleteInspiration(widget.id);
      ref.read(starChartProvider.notifier).selectNode(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);

    if (_loading) {
      return Center(
        child: CircularProgressIndicator(color: c.accent),
      );
    }

    final hasAudio = _audioPath.isNotEmpty && File(_audioPath).existsSync();
    final isMobile = Platform.isAndroid || Platform.isIOS;

    final header = Row(
      children: [
        Icon(Icons.star, color: c.accent, size: 16),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '# ${widget.id}',
            style: TextStyle(
              color: c.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.delete_outline, size: 18),
          color: c.textMuted,
          onPressed: _delete,
          tooltip: '删除',
        ),
        IconButton(
          icon: const Icon(Icons.close, size: 18),
          color: c.textMuted,
          onPressed: () =>
              ref.read(starChartProvider.notifier).selectNode(null),
          tooltip: '关闭',
        ),
      ],
    );

    final contentBody = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText(
          _content,
          style: TextStyle(
            color: c.textPrimary,
            fontSize: isMobile ? 15 : 14,
            height: 1.75,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Icon(Icons.access_time, size: 12, color: c.textMuted),
            const SizedBox(width: 4),
            Text(
              _formatTimestamp(_timestamp),
              style: TextStyle(color: c.textMuted, fontSize: 11),
            ),
          ],
        ),
        if (hasAudio) ...[
          const SizedBox(height: 16),
          _AudioPlayerWidget(audioPath: _audioPath),
        ],
        const SizedBox(height: 16),
        _AIInsightWidget(content: _content),
        const SizedBox(height: 16),
        _RelatedWidget(id: widget.id, content: _content, keyB64: widget.keyB64),
      ],
    );

    // ── 移动端：底部浮层 ──────────────────────────────────────────────────
    if (isMobile) {
      return SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            color: c.panel,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(100),
                blurRadius: 24,
                offset: const Offset(0, -6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 拖拽手柄
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 6),
                child: Container(
                  width: 36, height: 4,
                  decoration: BoxDecoration(
                    color: c.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              // 标题行
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 8, 4),
                child: header,
              ),
              Divider(color: c.border, height: 1),
              // 内容（最高占屏幕 55%）
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.55,
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  child: contentBody,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // ── 桌面端：固定宽度侧边栏 ────────────────────────────────────────────
    return Container(
      width: 280,
      decoration: BoxDecoration(
        color: c.panel,
        border: Border(left: BorderSide(color: c.border, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 12),
            child: header,
          ),
          Divider(color: c.border, height: 1),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: contentBody,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Audio Player Widget ──────────────────────────────────────────────────────

class _AudioPlayerWidget extends StatefulWidget {
  final String audioPath;
  const _AudioPlayerWidget({required this.audioPath});

  @override
  State<_AudioPlayerWidget> createState() => _AudioPlayerWidgetState();
}

class _AudioPlayerWidgetState extends State<_AudioPlayerWidget> {
  late final AudioPlayer _player;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  PlayerState _playerState = PlayerState.stopped;

  @override
  void initState() {
    super.initState();
    _player = AudioPlayer();
    _player.onDurationChanged.listen((d) {
      if (mounted) setState(() => _duration = d);
    });
    _player.onPositionChanged.listen((p) {
      if (mounted) setState(() => _position = p);
    });
    _player.onPlayerStateChanged.listen((s) {
      if (mounted) setState(() => _playerState = s);
    });
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _position = Duration.zero);
    });
    // Pre-load duration without auto-play
    _player.setSource(DeviceFileSource(widget.audioPath));
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _togglePlay() async {
    if (_playerState == PlayerState.playing) {
      await _player.pause();
    } else if (_playerState == PlayerState.paused) {
      await _player.resume();
    } else {
      // stopped or completed — play from source
      await _player.play(DeviceFileSource(widget.audioPath));
    }
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final isPlaying = _playerState == PlayerState.playing;
    final progress = _duration.inMilliseconds > 0
        ? (_position.inMilliseconds / _duration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header row
          Row(
            children: [
              Icon(Icons.graphic_eq,
                  color: c.accent, size: 13),
              const SizedBox(width: 5),
              Text(
                '语音录音',
                style: TextStyle(
                  color: c.accent,
                  fontSize: 11,
                  letterSpacing: 0.5,
                ),
              ),
              const Spacer(),
              Text(
                '${_fmt(_position)} / ${_fmt(_duration)}',
                style: TextStyle(
                  color: c.textMuted,
                  fontSize: 10,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Controls row
          Row(
            children: [
              // Play/pause button
              GestureDetector(
                onTap: _togglePlay,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.accentDim,
                    border: Border.all(
                        color: c.border, width: 0.8),
                    boxShadow: isPlaying
                        ? [
                            BoxShadow(
                              color: c.accent.withAlpha(60),
                              blurRadius: 8,
                              spreadRadius: 1,
                            )
                          ]
                        : null,
                  ),
                  child: Icon(
                    isPlaying ? Icons.pause : Icons.play_arrow,
                    color: isPlaying
                        ? c.textSecondary
                        : c.accent,
                    size: 18,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Progress slider
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 2.0,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5.0),
                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 10.0),
                    activeTrackColor: c.accent,
                    inactiveTrackColor: c.border,
                    thumbColor: c.textSecondary,
                    overlayColor: c.accent.withAlpha(30),
                  ),
                  child: Slider(
                    value: progress,
                    onChanged: (v) {
                      final ms = (v * _duration.inMilliseconds).toInt();
                      _player.seek(Duration(milliseconds: ms));
                    },
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── AI Insight Widget ────────────────────────────────────────────────────────

enum _InsightState { idle, loading, success, error }

class _AIInsightWidget extends ConsumerStatefulWidget {
  final String content;
  const _AIInsightWidget({required this.content});

  @override
  ConsumerState<_AIInsightWidget> createState() => _AIInsightWidgetState();
}

class _AIInsightWidgetState extends ConsumerState<_AIInsightWidget> {
  _InsightState _state = _InsightState.idle;
  String _result = '';
  String _error = '';

  Future<void> _fetch() async {
    if (widget.content.isEmpty) return;
    setState(() {
      _state = _InsightState.loading;
      _result = '';
      _error = '';
    });
    try {
      final persona = ref.read(personaProvider).value ?? '';
      final text = await GeminiService.analyzeInspiration(
        widget.content,
        persona: persona,
      );
      if (mounted) setState(() { _state = _InsightState.success; _result = text; });
    } catch (e) {
      if (mounted) setState(() { _state = _InsightState.error; _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    return switch (_state) {
      _InsightState.idle => _buildIdleButton(context),
      _InsightState.loading => _buildLoading(context),
      _InsightState.success => _buildResult(context),
      _InsightState.error => _buildError(context),
    };
  }

  Widget _buildIdleButton(BuildContext context) {
    final c = AppColors.of(context);
    return OutlinedButton.icon(
      onPressed: _fetch,
      icon: const Text('✨', style: TextStyle(fontSize: 12)),
      label: const Text('AI 洞察', style: TextStyle(fontSize: 12)),
      style: OutlinedButton.styleFrom(
        foregroundColor: c.accent,
        side: BorderSide(color: c.border, width: 0.8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  Widget _buildLoading(BuildContext context) {
    final c = AppColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 14, height: 14,
          child: CircularProgressIndicator(strokeWidth: 1.5, color: c.accent),
        ),
        const SizedBox(width: 8),
        Text('正在思考…', style: TextStyle(color: c.textMuted, fontSize: 12)),
      ],
    );
  }

  Widget _buildResult(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.borderSubtle, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('✨', style: TextStyle(fontSize: 11)),
              const SizedBox(width: 5),
              Text(
                'AI 洞察',
                style: TextStyle(color: c.accent, fontSize: 11, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => setState(() => _state = _InsightState.idle),
                child: Icon(Icons.close, size: 14, color: c.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Divider(color: c.borderSubtle, height: 1),
          const SizedBox(height: 8),
          SelectableText(
            _result,
            style: TextStyle(
              color: c.textSecondary,
              fontSize: 12,
              height: 1.65,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildError(BuildContext context) {
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _error,
          style: TextStyle(color: c.error, fontSize: 11),
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: _fetch,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            minimumSize: Size.zero,
            foregroundColor: c.accent,
          ),
          child: const Text('重试', style: TextStyle(fontSize: 11)),
        ),
      ],
    );
  }
}

// ─── Related Inspirations Widget ─────────────────────────────────────────────

class _RelatedWidget extends ConsumerStatefulWidget {
  final int id;
  final String content;
  final String keyB64;

  const _RelatedWidget({
    required this.id,
    required this.content,
    required this.keyB64,
  });

  @override
  ConsumerState<_RelatedWidget> createState() => _RelatedWidgetState();
}

class _RelatedWidgetState extends ConsumerState<_RelatedWidget> {
  List<int> _relatedIds = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_RelatedWidget old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id || old.content != widget.content) _load();
  }

  Future<void> _load() async {
    if (widget.content.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    setState(() { _loading = true; _relatedIds = []; });
    try {
      final ids = await rust.searchEcho(
        query: widget.content,
        excludeId: widget.id,
      );
      if (mounted) {
        setState(() {
          _relatedIds = ids.map((e) => e.toInt()).toList();
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);

    if (_loading) {
      return Row(
        children: [
          SizedBox(
            width: 12, height: 12,
            child: CircularProgressIndicator(strokeWidth: 1.5, color: c.accent),
          ),
          const SizedBox(width: 8),
          Text('寻找相关灵感…',
              style: TextStyle(color: c.textMuted, fontSize: 12)),
        ],
      );
    }

    if (_relatedIds.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.link, size: 13, color: c.accent),
            const SizedBox(width: 6),
            Text(
              '相关灵感',
              style: TextStyle(
                color: c.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w500,
                letterSpacing: 1.0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ..._relatedIds.take(5).map(
              (id) => _RelatedItem(id: id, keyB64: widget.keyB64),
            ),
      ],
    );
  }
}

class _RelatedItem extends ConsumerStatefulWidget {
  final int id;
  final String keyB64;

  const _RelatedItem({required this.id, required this.keyB64});

  @override
  ConsumerState<_RelatedItem> createState() => _RelatedItemState();
}

class _RelatedItemState extends ConsumerState<_RelatedItem> {
  String _preview = '…';
  String _date = '';
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final ins = await rust.getInspirationById(
        id: widget.id,
        keyB64: widget.keyB64,
      );
      if (mounted) {
        setState(() {
          _preview = ins.content.length > 70
              ? '${ins.content.substring(0, 70)}…'
              : ins.content;
          _date = ins.timestamp.length >= 10
              ? ins.timestamp.substring(0, 10)
              : ins.timestamp;
          _loaded = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() { _preview = '[已删除]'; _loaded = true; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return AnimatedOpacity(
      opacity: _loaded ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 300),
      child: GestureDetector(
        onTap: () => ref.read(starChartProvider.notifier).selectNode(widget.id),
        child: Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: c.card.withAlpha(180),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: c.border, width: 0.5),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Container(
                  width: 5, height: 5,
                  decoration: BoxDecoration(
                    color: c.accent,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _preview,
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                    if (_date.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          _date,
                          style: TextStyle(color: c.textMuted, fontSize: 10),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.arrow_forward_ios, size: 10, color: c.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}
