// EchoCard - 回声推荐卡片
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:aurora_notes/providers/inspiration_provider.dart';
import 'package:aurora_notes/src/rust/api/resonance.dart' as rust;
import 'package:aurora_notes/theme/app_colors.dart';

class EchoPanel extends ConsumerWidget {
  const EchoPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final echoState = ref.watch(echoStateProvider);
    final keyAsync = ref.watch(encryptionKeyProvider);

    if (echoState.echoIds.isEmpty || echoState.sourceId == null) return const SizedBox.shrink();

    return keyAsync.when(
      data: (keyB64) => _EchoList(
          sourceId: echoState.sourceId!,
          echoIds: echoState.echoIds,
          keyB64: keyB64),
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
    );
  }
}

class _EchoList extends StatefulWidget {
  final int sourceId;
  final List<int> echoIds;
  final String keyB64;

  const _EchoList(
      {required this.sourceId, required this.echoIds, required this.keyB64});

  @override
  State<_EchoList> createState() => _EchoListState();
}

class _EchoListState extends State<_EchoList> {
  bool _collapsed = false;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 可点击的标题行
          GestureDetector(
            onTap: () => setState(() => _collapsed = !_collapsed),
            behavior: HitTestBehavior.opaque,
            child: Row(
              children: [
                Icon(Icons.history, size: 14, color: c.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '灵感回声',
                    style: TextStyle(
                      color: c.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                AnimatedRotation(
                  turns: _collapsed ? -0.25 : 0,
                  duration: const Duration(milliseconds: 250),
                  child: Icon(
                    Icons.expand_more,
                    size: 16,
                    color: c.textMuted,
                  ),
                ),
              ],
            ),
          ),
          // 可收起的卡片列表
          AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child: AnimatedOpacity(
              opacity: _collapsed ? 0.0 : 1.0,
              duration: const Duration(milliseconds: 200),
              child: _collapsed
                  ? const SizedBox.shrink()
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 8),
                        // 刚才发送的灵感
                        _SourceCard(
                            id: widget.sourceId, keyB64: widget.keyB64),
                        // 关联回声分隔线 + 卡片
                        if (widget.echoIds.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                Expanded(
                                    child: Divider(
                                        color: c.border, height: 1)),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8),
                                  child: Text(
                                    '相关回声',
                                    style: TextStyle(
                                        color: c.textMuted, fontSize: 10),
                                  ),
                                ),
                                Expanded(
                                    child: Divider(
                                        color: c.border, height: 1)),
                              ],
                            ),
                          ),
                          ...widget.echoIds.take(5).map(
                                (id) => _EchoCard(
                                    sourceId: widget.sourceId,
                                    echoId: id,
                                    keyB64: widget.keyB64),
                              ),
                        ],
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EchoCard extends ConsumerStatefulWidget {
  final int sourceId;
  final int echoId;
  final String keyB64;

  const _EchoCard(
      {required this.sourceId, required this.echoId, required this.keyB64});

  @override
  ConsumerState<_EchoCard> createState() => _EchoCardState();
}

class _EchoCardState extends ConsumerState<_EchoCard> {
  String _preview = '…';
  String _fullContent = '';
  String _timestamp = '';
  bool _loaded = false;
  bool _expanded = false;
  bool? _isHelpful; // null: 未评价, true: 有用, false: 没道理

  @override
  void initState() {
    super.initState();
    _loadEcho();
  }

  Future<void> _loadEcho() async {
    try {
      final ins = await rust.getInspirationById(
        id: widget.echoId,
        keyB64: widget.keyB64,
      );
      if (mounted) {
        setState(() {
          _fullContent = ins.content;
          _preview = ins.content.length > 60
              ? '${ins.content.substring(0, 60)}…'
              : ins.content;
          _timestamp = ins.timestamp.length >= 10
              ? ins.timestamp.substring(0, 10)
              : ins.timestamp;
          _loaded = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _preview = '[已删除]';
          _fullContent = '[已删除]';
          _loaded = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return AnimatedOpacity(
      opacity: _loaded ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 400),
      child: GestureDetector(
        onTap: () => setState(() => _expanded = !_expanded),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOut,
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: _expanded
                ? c.overlay.withAlpha(240)
                : c.card.withAlpha(200),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _expanded
                  ? c.accent
                  : c.border,
              width: _expanded ? 1.0 : 0.5,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 星点
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: _expanded
                        ? c.textSecondary
                        : c.accent,
                    shape: BoxShape.circle,
                    boxShadow: _expanded
                        ? [
                            BoxShadow(
                              color: c.accent.withAlpha(80),
                              blurRadius: 6,
                            ),
                          ]
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedSize(
                      duration: const Duration(milliseconds: 250),
                      alignment: Alignment.topLeft,
                      child: Text(
                        _expanded ? _fullContent : _preview,
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 13,
                          height: 1.5,
                        ),
                        maxLines: _expanded ? 50 : 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (_timestamp.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          _timestamp,
                          style: TextStyle(
                            color: c.textMuted,
                            fontSize: 10,
                          ),
                        ),
                      ),
                    if (_expanded)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton.icon(
                              onPressed: _isHelpful != null
                                  ? null
                                  : () async {
                                      await ref
                                          .read(inspirationsProvider.notifier)
                                          .rateEcho(widget.sourceId,
                                              widget.echoId, true);
                                      if (mounted) {
                                        setState(() => _isHelpful = true);
                                      }
                                    },
                              icon: Icon(
                                Icons.thumb_up_alt_outlined,
                                size: 14,
                                color: _isHelpful == true
                                    ? c.accent
                                    : c.textMuted,
                              ),
                              label: Text(
                                '有用',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: _isHelpful == true
                                      ? c.accent
                                      : c.textMuted,
                                ),
                              ),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                            ),
                            const SizedBox(width: 8),
                            TextButton.icon(
                              onPressed: _isHelpful != null
                                  ? null
                                  : () async {
                                      await ref
                                          .read(inspirationsProvider.notifier)
                                          .rateEcho(widget.sourceId,
                                              widget.echoId, false);
                                      if (mounted) {
                                        setState(() => _isHelpful = false);
                                      }
                                    },
                              icon: Icon(
                                Icons.thumb_down_alt_outlined,
                                size: 14,
                                color: _isHelpful == false
                                    ? c.error
                                    : c.textMuted,
                              ),
                              label: Text(
                                '没道理',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: _isHelpful == false
                                      ? c.error
                                      : c.textMuted,
                                ),
                              ),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Source Card（刚才发送的灵感）────────────────────────────────────────────

class _SourceCard extends StatefulWidget {
  final int id;
  final String keyB64;

  const _SourceCard({required this.id, required this.keyB64});

  @override
  State<_SourceCard> createState() => _SourceCardState();
}

class _SourceCardState extends State<_SourceCard> {
  String _content = '';
  String _timestamp = '';
  bool _loaded = false;
  bool _expanded = false;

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
          _content = ins.content;
          _timestamp = ins.timestamp.length >= 10
              ? ins.timestamp.substring(0, 10)
              : ins.timestamp;
          _loaded = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded || _content.isEmpty) return const SizedBox.shrink();

    final c = AppColors.of(context);
    final preview = _content.length > 60
        ? '${_content.substring(0, 60)}…'
        : _content;

    return AnimatedOpacity(
      opacity: _loaded ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 300),
      child: GestureDetector(
        onTap: () => setState(() => _expanded = !_expanded),
        child: Container(
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: c.accentDim,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: c.accent.withAlpha(80), width: 0.8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.auto_awesome, size: 11, color: c.accent),
                  const SizedBox(width: 5),
                  Text(
                    '刚才记录',
                    style: TextStyle(
                      color: c.accent,
                      fontSize: 10,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    _timestamp,
                    style: TextStyle(color: c.textMuted, fontSize: 10),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                alignment: Alignment.topLeft,
                child: Text(
                  _expanded ? _content : preview,
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
