// 搜索结果列表面板
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:aurora_notes/providers/search_provider.dart';
import 'package:aurora_notes/providers/star_chart_provider.dart';
import 'package:aurora_notes/providers/inspiration_provider.dart';
import 'package:aurora_notes/theme/app_colors.dart';

class SearchResultsPanel extends ConsumerWidget {
  const SearchResultsPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = AppColors.of(context);
    final search = ref.watch(searchProvider);
    if (!search.isActive || search.query.isEmpty) return const SizedBox.shrink();

    return Container(
      width: 280,
      constraints: const BoxConstraints(maxHeight: 400),
      decoration: BoxDecoration(
        color: c.panel.withAlpha(240),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.borderSubtle, width: 0.5),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF000000).withAlpha(80),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 标题
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Row(
              children: [
                Icon(Icons.auto_awesome, color: c.accent, size: 14),
                const SizedBox(width: 6),
                Text(
                  search.isSearching
                      ? '正在搜索…'
                      : '找到 ${search.results.length} 颗相关星辰',
                  style: TextStyle(
                    color: c.textSecondary,
                    fontSize: 11,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: c.borderSubtle),
          // 结果列表
          if (search.isSearching)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.5,
                    color: c.accent,
                  ),
                ),
              ),
            )
          else if (search.results.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: Text(
                  '未找到相关星辰',
                  style: TextStyle(color: c.textMuted, fontSize: 12),
                ),
              ),
            )
          else
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: search.results.length,
                itemBuilder: (context, index) {
                  final result = search.results[index];
                  return _SearchResultItem(
                    id: result.id,
                    score: result.score,
                    index: index,
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _SearchResultItem extends ConsumerWidget {
  final int id;
  final double score;
  final int index;

  const _SearchResultItem({
    required this.id,
    required this.score,
    required this.index,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = AppColors.of(context);
    final inspirations = ref.watch(inspirationsProvider).value ?? [];
    final ins = inspirations.where((i) => i.id == id).firstOrNull;
    if (ins == null) return const SizedBox.shrink();

    final isSelected = ref.watch(starChartProvider).selectedId == id;

    return InkWell(
      onTap: () {
        ref.read(starChartProvider.notifier).selectNode(id);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? c.accentDim : Colors.transparent,
          border: Border(
            left: BorderSide(
              color: isSelected ? c.accent : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 预览文字
            Text(
              ins.preview.isNotEmpty ? ins.preview : ins.content.substring(0, ins.content.length.clamp(0, 30)),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isSelected ? c.textPrimary : c.textSecondary,
                fontSize: 12,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 4),
            // 分数 + 时间
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: c.accentDim,
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(
                    '${(score * 100).toStringAsFixed(0)}%',
                    style: TextStyle(
                      color: c.accent,
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _formatTime(ins.timestamp),
                    style: TextStyle(color: c.textMuted, fontSize: 9),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatTime(String iso) {
    try {
      final dt = DateTime.parse(iso).toLocal();
      return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return iso;
    }
  }
}
