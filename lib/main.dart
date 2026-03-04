// 极光笔记 — Aurora Notes
// macOS 桌面端灵感捕捉与星空可视化工具
import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:aurora_notes/src/rust/frb_generated.dart';
import 'package:aurora_notes/providers/inspiration_provider.dart';
import 'package:aurora_notes/providers/star_chart_provider.dart';
import 'package:aurora_notes/widgets/star_chart/viewer.dart';
import 'package:aurora_notes/widgets/capture/capture_bar.dart';
import 'package:aurora_notes/widgets/echo_card.dart';
import 'package:aurora_notes/widgets/inspiration_detail_panel.dart';
import 'package:aurora_notes/widgets/search_results_panel.dart';
import 'package:aurora_notes/providers/search_provider.dart';
import 'package:aurora_notes/providers/persona_provider.dart';
import 'package:aurora_notes/providers/theme_provider.dart';
import 'package:aurora_notes/services/api_server.dart';
import 'package:aurora_notes/services/gemini_service.dart';
import 'package:aurora_notes/services/summary_service.dart';
import 'package:aurora_notes/theme/app_colors.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RustLib.init();
  runApp(const ProviderScope(child: AuroraNotesApp()));
}

class AuroraNotesApp extends ConsumerWidget {
  const AuroraNotesApp({super.key});

  static ThemeData _buildTheme({required AppColors c, required Brightness brightness}) {
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: c.scaffold,
      colorScheme: ColorScheme.fromSeed(
        seedColor: c.accent,
        brightness: brightness,
        surface: c.panel,
      ),
      extensions: [c],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp(
      title: '极光笔记',
      debugShowCheckedModeBanner: false,
      theme: _buildTheme(c: AppColors.light, brightness: Brightness.light),
      darkTheme: _buildTheme(c: AppColors.dark, brightness: Brightness.dark),
      themeMode: themeMode,
      home: const AuroraHomePage(),
    );
  }
}

class AuroraHomePage extends ConsumerStatefulWidget {
  const AuroraHomePage({super.key});

  @override
  ConsumerState<AuroraHomePage> createState() => _AuroraHomePageState();
}

class _AuroraHomePageState extends ConsumerState<AuroraHomePage>
    with SingleTickerProviderStateMixin {
  bool _initializing = true;
  String? _initError;
  late AnimationController _fadeIn;
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  final _apiServer = ApiServer();

  @override
  void initState() {
    super.initState();
    _fadeIn = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _init();
  }

  Future<void> _init() async {
    try {
      debugPrint('[Aurora] _init() 开始');
      // 初始化密钥（会自动创建或加载）
      debugPrint('[Aurora] 正在读取/创建加密密钥...');
      await ref.read(encryptionKeyProvider.future);
      debugPrint('[Aurora] ✅ 加密密钥就绪');
      // 触发灵感列表加载（会初始化数据库）
      debugPrint('[Aurora] 正在加载灵感列表...');
      ref.invalidate(inspirationsProvider);
      debugPrint('[Aurora] ✅ 灵感列表已触发加载');
      if (mounted) {
        setState(() => _initializing = false);
        _fadeIn.forward();
        debugPrint('[Aurora] ✅ 初始化完成，进入主界面');
        // 启动本地 API 服务，供 openclaw 等外部工具写入灵感
        _apiServer.start(
          onCapture: (content) =>
              ref.read(inspirationsProvider.notifier).saveInspiration(content),
          onGetCount: () =>
              ref.read(inspirationsProvider).value?.length ?? 0,
        );
      }
    } catch (e, stack) {
      debugPrint('[Aurora] ❌ 初始化失败: $e');
      debugPrint('[Aurora] ❌ Stack: $stack');
      if (mounted) {
        setState(() {
          _initializing = false;
          _initError = e.toString();
        });
      }
    }
  }

  @override
  void dispose() {
    _apiServer.stop();
    _fadeIn.dispose();
    _searchController.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () async {
      await ref.read(searchProvider.notifier).performSearch(query);
      // 同步搜索结果到星图高亮 + 搜索星座连线
      final results = ref.read(searchProvider).results;
      ref.read(starChartProvider.notifier).setHighlightedIds(
        results.map((r) => r.id).toSet(),
      );
      ref.read(starChartProvider.notifier).setSearchConnections(
        results.map((r) => r.id).toList(), // 已按相关度排序
      );
    });
  }

  void _closeSearch() {
    _searchController.clear();
    _searchDebounce?.cancel();
    ref.read(searchProvider.notifier).clearSearch();
    ref.read(starChartProvider.notifier).setHighlightedIds({});
    ref.read(starChartProvider.notifier).setSearchConnections([]);
  }

  @override
  Widget build(BuildContext context) {
    if (_initializing) return _buildLoading();
    if (_initError != null) return _buildError();
    return _buildMain();
  }

  Widget _buildLoading() {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Color(0xFF6C9EC8),
              ),
            ),
            SizedBox(height: 16),
            Text(
              '正在唤醒星空…',
              style: TextStyle(
                color: Color(0xFF5A7A9A),
                fontSize: 13,
                letterSpacing: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError() {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Color(0xFFE85555), size: 36),
            const SizedBox(height: 12),
            Text(
              '初始化失败',
              style: TextStyle(color: Colors.white.withAlpha(200), fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(
              _initError ?? '',
              style: const TextStyle(color: Color(0xFF5A7A9A), fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMain() {
    final hasSelection = ref.watch(starChartProvider).selectedId != null;
    final isSearchActive = ref.watch(searchProvider).isActive;
    final hasOverlay = hasSelection || isSearchActive;

    return FadeTransition(
      opacity: _fadeIn,
      child: PopScope(
        canPop: !hasOverlay,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          // 返回键优先级：详情面板 > 搜索框
          if (hasSelection) {
            ref.read(starChartProvider.notifier).selectNode(null);
          } else if (isSearchActive) {
            _closeSearch();
          }
        },
        child: Scaffold(
        appBar: (Platform.isAndroid || Platform.isIOS) ? _buildAppBar() : null,
        body: Row(
          children: [
            // 主区域：星图 + 捕捉栏（星图区域始终保持深色背景）
            Expanded(
              child: Stack(
                children: [
                  Container(
                    color: const Color(0xFF080F1C),
                    child: const StarChartViewer(),
                  ),

                  // 左上角标题（桌面端）
                  if (!Platform.isAndroid && !Platform.isIOS)
                    Positioned(
                      top: 16,
                      left: 20,
                      child: _buildTitle(),
                    ),

                  // 右上角仿真人设卡片（移动端隐藏）
                  if (!Platform.isAndroid && !Platform.isIOS)
                    Positioned(
                      top: 16,
                      right: 20,
                      child: _buildPersonaCard(),
                    ),

                  // 移动端搜索框（AppBar 下方展开）
                  if (Platform.isAndroid || Platform.isIOS)
                    Positioned(
                      top: 8,
                      left: 16,
                      right: 16,
                      child: _buildSearchBar(),
                    ),

                  // 右下角回声面板
                  const Positioned(
                    right: 16,
                    bottom: 90,
                    child: SizedBox(
                      width: 280,
                      child: EchoPanel(),
                    ),
                  ),

                  // 左侧搜索结果面板
                  const Positioned(
                    left: 20,
                    top: 80,
                    child: SearchResultsPanel(),
                  ),

                  // 底部捕捉栏
                  const Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: CaptureBar(),
                  ),

                  // 移动端详情面板（底部浮层，滑入/滑出动画）
                  if (Platform.isAndroid || Platform.isIOS)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: AnimatedSlide(
                        offset: hasSelection
                            ? Offset.zero
                            : const Offset(0, 1.5),
                        duration: const Duration(milliseconds: 320),
                        curve: hasSelection ? Curves.easeOut : Curves.easeIn,
                        child: IgnorePointer(
                          ignoring: !hasSelection,
                          child: const InspirationDetailPanel(),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // 桌面端侧边详情面板
            if (!(Platform.isAndroid || Platform.isIOS) && hasSelection)
              const InspirationDetailPanel(),
          ],
        ),
      ),
      ),   // PopScope
    );
  }

  AppBar _buildAppBar() {
    final c = AppColors.of(context);
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;
    return AppBar(
      backgroundColor: const Color(0xFF080F1C),
      elevation: 0,
      titleSpacing: 20,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '极光笔记',
            style: TextStyle(
              color: c.textSecondary,
              fontSize: 18,
              fontWeight: FontWeight.w300,
              letterSpacing: 4,
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: 'API 运行中 · localhost:${ApiServer.port}',
            child: Container(
              width: 6, height: 6,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFF4ACA7A),
                boxShadow: [BoxShadow(color: Color(0x554ACA7A), blurRadius: 4)],
              ),
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
          icon: Icon(
            isDark ? Icons.wb_sunny_outlined : Icons.nights_stay_outlined,
            size: 18,
            color: c.textMuted,
          ),
        ),
        _buildSearchToggle(),
        _buildMobileMenu(),
      ],
    );
  }

  Widget _buildMobileMenu() {
    final c = AppColors.of(context);
    return PopupMenuButton<_MenuAction>(
      icon: Icon(Icons.more_vert, color: c.textSecondary, size: 22),
      color: const Color(0xFF141E30),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: (action) async {
        switch (action) {
          case _MenuAction.seed:
            _seed(ref);
          case _MenuAction.reset:
            _resetAll(ref);
          case _MenuAction.export:
            final messenger = ScaffoldMessenger.of(context);
            try {
              final path = await ref.read(inspirationsProvider.notifier).exportToMarkdown();
              messenger.showSnackBar(SnackBar(content: Text('已导出至: $path')));
            } catch (e) {
              messenger.showSnackBar(SnackBar(content: Text('导出失败: $e')));
            }
          case _MenuAction.insight:
            _showGlobalSummaryDialog(ref);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: _MenuAction.seed,
          child: Row(children: [
            Icon(Icons.auto_awesome, size: 16, color: c.accent),
            const SizedBox(width: 10),
            Text('唤醒仿真', style: TextStyle(color: c.accent, fontSize: 14)),
          ]),
        ),
        PopupMenuItem(
          value: _MenuAction.reset,
          child: Row(children: [
            Icon(Icons.refresh, size: 16, color: c.error),
            const SizedBox(width: 10),
            Text('重置星空', style: TextStyle(color: c.error, fontSize: 14)),
          ]),
        ),
        PopupMenuItem(
          value: _MenuAction.export,
          child: Row(children: [
            Icon(Icons.download_outlined, size: 16, color: c.textSecondary),
            const SizedBox(width: 10),
            Text('导出星空', style: TextStyle(color: c.textSecondary, fontSize: 14)),
          ]),
        ),
        PopupMenuItem(
          value: _MenuAction.insight,
          child: Row(children: [
            Icon(Icons.psychology_outlined, size: 16, color: c.aiAccent),
            const SizedBox(width: 10),
            Text('宇宙洞察', style: TextStyle(color: c.aiAccent, fontSize: 14)),
          ]),
        ),
      ],
    );
  }

  Widget _buildTitle() {
    final c = AppColors.of(context);
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              '极光笔记',
              style: TextStyle(
                color: c.textSecondary,
                fontSize: 18,
                fontWeight: FontWeight.w300,
                letterSpacing: 4,
              ),
            ),
            const SizedBox(width: 6),
            // API 在线指示点
            Tooltip(
              message: 'API 运行中 · localhost:${ApiServer.port}',
              child: Container(
                width: 6, height: 6,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFF4ACA7A),
                  boxShadow: [BoxShadow(color: Color(0x554ACA7A), blurRadius: 4)],
                ),
              ),
            ),
            if (!Platform.isAndroid && !Platform.isIOS) ...[
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => _seed(ref),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  backgroundColor: c.accentDim,
                ),
                child: Text('唤醒仿真', style: TextStyle(color: c.accent, fontSize: 10)),
              ),
              const SizedBox(width: 6),
              TextButton(
                onPressed: () => _resetAll(ref),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  backgroundColor: c.error.withAlpha(20),
                ),
                child: Text('重置星空', style: TextStyle(color: c.error, fontSize: 10)),
              ),
              const SizedBox(width: 6),
              TextButton(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    final path = await ref.read(inspirationsProvider.notifier).exportToMarkdown();
                    messenger.showSnackBar(SnackBar(content: Text('已导出至: $path')));
                  } catch (e) {
                    messenger.showSnackBar(SnackBar(content: Text('导出失败: $e')));
                  }
                },
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  backgroundColor: c.overlay,
                ),
                child: Text('导出星空', style: TextStyle(color: c.textSecondary, fontSize: 10)),
              ),
              const SizedBox(width: 6),
              TextButton(
                onPressed: () => _showGlobalSummaryDialog(ref),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  backgroundColor: c.aiAccent.withAlpha(isDark ? 30 : 20),
                ),
                child: Text('宇宙洞察', style: TextStyle(color: c.aiAccent, fontSize: 10)),
              ),
              const SizedBox(width: 6),
            ],
            // 主题切换按钮
            InkWell(
              onTap: () => ref.read(themeModeProvider.notifier).toggle(),
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: Icon(
                  isDark ? Icons.wb_sunny_outlined : Icons.nights_stay_outlined,
                  size: 14,
                  color: c.textMuted,
                ),
              ),
            ),
            const SizedBox(width: 4),
            // 搜索按钮
            _buildSearchToggle(),
          ],
        ),
        // 展开的搜索框
        _buildSearchBar(),
        const SizedBox(height: 2),
        Consumer(builder: (context, ref, _) {
          final c2 = AppColors.of(context);
          final asyncInsps = ref.watch(inspirationsProvider);
          final count = asyncInsps.value?.length ?? 0;
          return Text(
            '$count 颗星辰',
            style: TextStyle(
              color: c2.textMuted,
              fontSize: 11,
              letterSpacing: 2,
            ),
          );
        }),
      ],
    );
  }

  Widget _buildPersonaCard() {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: c.panel.withAlpha(220),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.borderSubtle, width: 0.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 头像
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                colors: [Color(0xFF6C9EC8), Color(0xFF8B5CF6)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF6C9EC8).withAlpha(60),
                  blurRadius: 8,
                ),
              ],
            ),
            child: const Center(
              child: Text(
                '浅',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          // 信息
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '林浅',
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'AI PM · 腾讯 · 深圳南山',
                style: TextStyle(
                  color: c.textMuted,
                  fontSize: 10,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _personaTag('盲盒控'),
                  const SizedBox(width: 4),
                  _personaTag('AI PM'),
                  const SizedBox(width: 4),
                  _personaTag('南山漂'),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSearchToggle() {
    return Consumer(builder: (context, ref, _) {
      final isActive = ref.watch(searchProvider).isActive;
      return IconButton(
        onPressed: () {
          if (isActive) {
            _closeSearch();
          } else {
            ref.read(searchProvider.notifier).toggleSearch();
          }
        },
        icon: Builder(builder: (ctx) {
          final c = AppColors.of(ctx);
          return Icon(
            isActive ? Icons.close : Icons.search,
            color: isActive ? c.error : c.accent,
            size: 16,
          );
        }),
        padding: const EdgeInsets.all(4),
        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
        style: IconButton.styleFrom(
          backgroundColor: isActive
              ? AppColors.of(context).error.withAlpha(20)
              : AppColors.of(context).accentDim,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
        tooltip: isActive ? '关闭搜索' : '搜索星空',
      );
    });
  }

  Widget _buildSearchBar() {
    return Consumer(builder: (context, ref, _) {
      final isActive = ref.watch(searchProvider).isActive;
      final c = AppColors.of(context);
      return AnimatedSize(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        child: isActive
            ? Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Container(
                  width: 280,
                  height: 36,
                  decoration: BoxDecoration(
                    color: c.panel,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: c.accentDim, width: 0.5),
                  ),
                  child: Row(
                    children: [
                      const SizedBox(width: 12),
                      Icon(Icons.search, color: c.textMuted, size: 14),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          onChanged: _onSearchChanged,
                          autofocus: true,
                          style: TextStyle(color: c.textPrimary, fontSize: 12),
                          decoration: InputDecoration(
                            hintText: '搜索星空中的灵感…',
                            hintStyle: TextStyle(color: c.textMuted, fontSize: 12),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                        ),
                      ),
                      if (_searchController.text.isNotEmpty)
                        IconButton(
                          onPressed: () {
                            _searchController.clear();
                            _onSearchChanged('');
                          },
                          icon: Icon(Icons.clear, size: 12, color: c.textMuted),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                        ),
                      const SizedBox(width: 4),
                    ],
                  ),
                ),
              )
            : const SizedBox.shrink(),
      );
    });
  }

  Widget _personaTag(String label) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: c.accentDim,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: c.border.withAlpha(120), width: 0.5),
      ),
      child: Text(
        label,
        style: TextStyle(color: c.accent, fontSize: 9, letterSpacing: 0.5),
      ),
    );
  }

  void _seed(WidgetRef ref) {
    final contents = [
      // 职场压力与 AI 瓶颈 (30)
      "DAU 又掉了 0.5%，元宝的竞品分析写到凌晨三点，AI 原生真的难做。",
      "老板说要‘颠覆搜索体验’，可模型现在的调优还是会有幻觉，我也很幻觉。",
      "今天在滨海大厦的电梯里，看到比我晚两届的学弟已经是 T10 了，心绪乱了。",
      "用户说：‘这 AI 聊起来像个没感情的客服’。我对着屏幕发呆了很久。",
      "南山科兴的灯光为什么永远熄不灭？每盏灯下都是一个迷茫的灵魂吗？",
      "今天评审被 Leader 狠批了，说我的 Prompt 调优思路太窄。我该怎么宽？",
      "产品逻辑自洽了，用户却不买单。AI 原生到底是伪命题还是我能力不够？",
      "又是周三，又是大组会，又是毫无进展的数据看板。",
      "在深大附近的咖啡厅坐了一下午，试了 50 个 Prompt，没一个灵动的。",
      "腾讯的工牌带久了，好像脖子都变重了。我想念大理的云。",
      "做社交 AI，最怕的是 AI 懂社交了，人却不想社交了。",
      "晚上的宵夜是 7-11 的关东煮，看着滨海大厦的 logo，觉得这光有点刺眼。",
      "竞品元宝上线了新功能，数据瞬间拉开差距。我感觉像在追风，却没风。",
      "下班时的深南大道，车流像星河，但我这颗星有点暗。",
      "又要写 Q3 规划了，词汇表里除了‘生态、驱动、赋能’还有什么？",
      "用户在反馈区骂‘弱智 AI’。我也觉得自己挺弱智的，竟然在哭。",
      "PM 到底是创造世界的人，还是修剪世界的花匠？",
      "AI 聊天的终点是什么？是人类不再寂寞，还是人类更加孤独？",
      "第 1001 次调整对话记忆树。我想把我的迷茫也种在树里。",
      "今天在食堂碰见前同事，他去创业做大模型了，眼里有光。我眼里的光呢？",
      "28 岁。5 年工龄。在大厂的螺丝钉丛里，我快生锈了。",
      "用户留存曲线像极了我的心情，一路下跌，没有回弹。",
      "为了追求那个‘Wow Moment’，我已经三个周末没休息了。",
      "元宝的那个细节做得真好……承认对手优秀，比优化更难受。",
      "深夜运营群突然炸了，一个边缘 Case 导致的线上 Bug。南山的夜，真冷。",
      "总是在追赶 AGI 的幻影，却忘了身后一地鸡毛的生活。",
      "每天都在算算力，算成本，什么时候能算算我自己的快乐成本？",
      "如果 AI 真的能模拟我，它会感觉到累吗？",
      "想做一个有温度的产品，可 KPI 是冷冰冰的数字。",
      "凌晨两点的大冲，连路灯都在打哈欠。我还在等打车排队。",

      // 生活压力与财务 (20)
      "房租又涨了 300，南山的房东大概觉得大家都发了财。",
      "上个月买了顶顶（Labubu），拆出隐藏款的那一秒，是我这个月唯一的快乐。",
      "2 万月薪在深圳听着挺多，交完房租、社保、给心意的护肤品，居然也就剩那点。",
      "看着衣柜里的 LV Neverfull，想起刚毕业时攒钱买它的傻样。现在只想要个结实的帆布包。",
      "以前迷恋名牌，觉得那是身份；现在迷恋 Labubu，觉得那是命。",
      "外卖已经连吃了一周了，南山区的轻食真的又贵又难吃。",
      "男朋友失业一个月了，他不好意思开口，我只好假装不知道他在发愁。",
      "每个月 10 号发工资，11 号还信用卡，12 号就开始算接下来的日子怎么过。",
      "消费降级不是不买东西，而是买了没用的东西（比如盲盒）来补救心情。",
      "看到好朋友在朋友圈晒新买的香奈儿，我默默关掉了屏幕，去拆我的盲盒。",
      "深圳的白领，表面是精致的 PPT 高手，内里是算计着打折外卖的抠门精。",
      "如果赚钱的速度能赶上我想逃离深圳的速度就好了。",
      "Labubu 乖，只有你不会跟我谈 KPI。",
      "想换个好点的手机，算了一下账单，还是算了，旧的还能撑撑。",
      "以前周末去看展，现在周末在家睡觉。省钱，也省心。",
      "生活已经这么苦了，给 Labubu 买件小衣服怎么了？",
      "在万象天地逛街，感觉空气里都飘着人民币的味道。我不属于这里。",
      "为什么南山的奶茶都要 30 块？这喝的是快乐水还是血液？",
      "为了省 10 块钱快递费，我宁愿自己去蜂巢取。我变了。",
      "每个月都在透支，感觉自己的人生也是在透支模型算力。",

      // 情感纽带与摩擦 (20)
      "男朋友今天投了 20 份简历，全没回音。晚饭他主动去洗了碗，我看不得这个。",
      "他在客厅抽烟，我在房间改 PRD。一墙之隔，两个失落的灵魂。",
      "我们以前谈梦想，现在谈‘下个月房租怎么办’。",
      "其实他失业我不怕，我怕的是他看我的眼神里带了卑微。",
      "28 岁了，家里在催婚，可我们连在深圳安家的首付都看不见边。",
      "他说想回老家，我沉默了。回老家我能做什么？继续做 AI 吗？",
      "今天因为他没倒垃圾吵了一架。其实不是垃圾的问题，是我太累了。",
      "想起三年前在欢乐海岸，他跟我说要给我一个家。现在，家在出租屋里。",
      "看着他在沙发上睡觉的样子，觉得他又可怜又可恨，更多的是心疼。",
      "爱是什么？爱是在你失业的时候，我还能给你买你喜欢的模型。",
      "我们在深圳的奋斗，到底是为了留下来，还是为了攒够离开的资本？",
      "很久没有一起看电影了。他说电影票太贵，其实是因为没心情。",
      "他问我：‘浅，如果我一直找不到工作呢？’我抱住他，没说话。",
      "感情在琐碎的房租和加班里，磨损得好厉害。",
      "我怀念那个还会给我惊喜的男孩，而不是现在这个满脸胡茬的男人。",
      "今天他在帮我调 Prompt，我们终于有了一点共同话题。那一刻很温暖。",
      "如果我们可以不用考虑钱，我们大概会过得很幸福吧。",
      "南山的夜晚，有多少像我们这样相互取暖又相互伤害的恋人？",
      "他说明天要去跑滴滴试试，我哭了。我心里的他，不应该是这样的。",
      "不管未来怎样，先吃好这顿 15 块钱的大排档吧。",

      // 破碎的感性瞬间 (30)
      "南山的晚霞是紫色的，像极了我那个没完成的梦。",
      "深南大道上的树，总是绿得那么整齐，整齐得让人压抑。",
      "28 岁的人生，是不是已经定型了？",
      "在海滨公园看海，觉得海浪比人类的逻辑自洽多了。",
      "偶尔会想，如果当年没来深圳，我现在会在哪里？",
      "路过曾经买过包包的专柜，我头也不回地走了。那是另一个我的终点。",
      "孤独是，你站在滨海大厦的顶层，发现脚下的灯火没一盏是为你亮的。",
      "买了一束 9 块 9 的玫瑰，放在凌乱的工位上。这是我最后的仪式感。",
      "天空没有星星，南山的夜空只有光污染。",
      "想回家。回那个没有 AI、没有 KPI、只有外婆煮的粥的地方。",
      "人这一辈子，到底是在追求什么？",
      "我在星空里画了一颗星星，它是林浅，也是所有迷茫的女生。",
      "风吹过深大校园的时候，我仿佛看到了 22 岁的自己，背着书包，满眼希望。",
      "时间是一场无声的劫掠，偷走了我的胶原蛋白，也偷走了我的勇气。",
      "如果人生可以 Reset 键……不，我可能还是会选这条路。我不甘心。",
      "雨后的南山，空气里有股泥土的味道。那是活着的味道。",
      "想大哭一场，但想到明天还要开会，得控制眼部浮肿。",
      "有时候觉得我也像个 AI，每天处理着固定的格式，说着固定的废话。",
      "这一年的记录，全是对抗平庸的努力，和被平庸吞噬的恐惧。",
      "林浅，你要加油啊。哪怕星空再暗，你也是一颗星。",
      "那些买过的 LV，都躺在盒子里落灰。就像我曾经的虚荣，也落灰了。",
      "Labubu 眨着眼看我，仿佛在说：‘别怕，你还有我。’",
      "在大厂待久了，觉得自己像个数字。在星空里，我觉得自己是光。",
      "总有一天，我会离开这里。带着我的 Labubu，和那个依然爱我的男孩。",
      "生活很苦，但星光很甜。",
      "每一个熬过的深夜，都是通往未来的台阶。希望台阶尽头有玫瑰。",
      "今天在地铁里看到一个女孩在哭。我递给她一张纸巾，没问为什么。",
      "南山的夜，其实也有温柔的一面。只要你不去想工作。",
      "愿所有努力的人，都能被这个世界温柔以待。",
      "28 岁生日。我许了个愿：希望能看到真实的星空。",
    ];

    ref.read(inspirationsProvider.notifier).seedPersonaData(contents);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已成功唤醒 100 颗关于林浅生活的星辰…')),
    );
  }

  void _resetAll(WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF162030),
        title: const Text('重置星空', style: TextStyle(color: Color(0xFFE85555), fontSize: 16)),
        content: const Text(
          '确定要清除所有灵感数据吗？\n此操作不可撤销。',
          style: TextStyle(color: Color(0xFFC0D8EE), fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消', style: TextStyle(color: Color(0xFF5A7A9A))),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await ref.read(inspirationsProvider.notifier).resetAll();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('星空已重置，一切归于寂静…')),
                );
              }
            },
            child: const Text('确认重置', style: TextStyle(color: Color(0xFFE85555))),
          ),
        ],
      ),
    );
  }

  void _showGlobalSummaryDialog(WidgetRef ref) {
    showDialog(context: context, builder: (_) => const _GlobalSummaryDialog());
  }
}

// ─── Global Summary Dialog ────────────────────────────────────────────────────

enum _SummaryState { idle, loading, success, error }

class _GlobalSummaryDialog extends ConsumerStatefulWidget {
  const _GlobalSummaryDialog();

  @override
  ConsumerState<_GlobalSummaryDialog> createState() => _GlobalSummaryDialogState();
}

class _GlobalSummaryDialogState extends ConsumerState<_GlobalSummaryDialog> {
  _SummaryState _state = _SummaryState.idle;
  String _result = '';
  String _error = '';
  bool _updatingPersona = false;

  @override
  void initState() {
    super.initState();
    _loadCached();
  }

  List<String> get _contents =>
      ref.read(inspirationsProvider).value?.map((i) => i.content).toList() ?? [];

  /// 启动时先读缓存，有就展示，没有就停在 idle 等用户点击
  Future<void> _loadCached() async {
    final cached = await SummaryService.load();
    if (!mounted) return;
    if (cached.trim().isNotEmpty) {
      setState(() { _state = _SummaryState.success; _result = cached; });
    }
    // 没有缓存：保持 idle 状态，由用户主动触发
  }

  /// 调用 Gemini 生成新洞察并保存缓存
  Future<void> _generate() async {
    setState(() { _state = _SummaryState.loading; _error = ''; });
    try {
      final persona = ref.read(personaProvider).value ?? '';
      final text = await GeminiService.summarizeAll(_contents, persona: persona);
      await SummaryService.save(text);
      if (mounted) setState(() { _state = _SummaryState.success; _result = text; });
    } catch (e) {
      if (mounted) setState(() { _state = _SummaryState.error; _error = e.toString(); });
    }
  }

  Future<void> _updatePersona() async {
    setState(() => _updatingPersona = true);
    try {
      final newPersona = await GeminiService.generatePersona(_contents);
      await ref.read(personaProvider.notifier).setPersona(newPersona);
      if (mounted) _generate(); // 用新画像重新生成洞察
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('画像更新失败: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingPersona = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final personaAsync = ref.watch(personaProvider);
    final hasPersona = personaAsync.value?.trim().isNotEmpty == true;
    final hasCachedResult = _state == _SummaryState.success;
    final contents = _contents;

    return Dialog(
      backgroundColor: const Color(0xFF0D1520),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: SizedBox(
        width: 620,
        height: 520,
        child: Column(
          children: [
            // 标题栏
            Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 14),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0xFF1E3048), width: 1)),
              ),
              child: Row(
                children: [
                  const Text('✦', style: TextStyle(color: Color(0xFFB08DE8), fontSize: 14)),
                  const SizedBox(width: 8),
                  const Text(
                    '宇宙洞察',
                    style: TextStyle(
                      color: Color(0xFFD0B8F8),
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 2,
                    ),
                  ),
                  if (contents.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Text(
                      '${contents.length} 颗星辰',
                      style: const TextStyle(color: Color(0xFF4A4A6A), fontSize: 11),
                    ),
                  ],
                  const Spacer(),
                  // 有结果时显示"重新生成"按钮
                  if (hasCachedResult)
                    TextButton(
                      onPressed: _generate,
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF6A5A8A),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: Size.zero,
                      ),
                      child: const Text('重新生成', style: TextStyle(fontSize: 10)),
                    ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 16, color: Color(0xFF5A7A9A)),
                    onPressed: () => Navigator.of(context).pop(),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  ),
                ],
              ),
            ),
            // 主内容区
            Expanded(
              child: switch (_state) {
                // 首次打开，尚未生成过
                _SummaryState.idle => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('✦', style: TextStyle(color: Color(0xFF4A3A6A), fontSize: 32)),
                        const SizedBox(height: 16),
                        const Text(
                          '尚未生成过宇宙洞察',
                          style: TextStyle(color: Color(0xFF5A4A7A), fontSize: 13, letterSpacing: 1),
                        ),
                        const SizedBox(height: 24),
                        ElevatedButton(
                          onPressed: _generate,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2A1A4A),
                            foregroundColor: const Color(0xFFB08DE8),
                            side: const BorderSide(color: Color(0xFF4A3A6A), width: 0.8),
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: const Text('开始洞察', style: TextStyle(fontSize: 13, letterSpacing: 2)),
                        ),
                      ],
                    ),
                  ),
                _SummaryState.loading => const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 24, height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFB08DE8)),
                        ),
                        SizedBox(height: 14),
                        Text(
                          '正在观测宇宙…',
                          style: TextStyle(color: Color(0xFF5A4A7A), fontSize: 13, letterSpacing: 2),
                        ),
                      ],
                    ),
                  ),
                _SummaryState.success => SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: SelectableText(
                      _result,
                      style: const TextStyle(color: Color(0xFFCDBEEA), fontSize: 13, height: 1.75),
                    ),
                  ),
                _SummaryState.error => Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _error,
                          style: const TextStyle(color: Color(0xFFE85555), fontSize: 12, height: 1.5),
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: _generate,
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFFB08DE8),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          ),
                          child: const Text('重试'),
                        ),
                      ],
                    ),
                  ),
              },
            ),
            // 用户画像底栏
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0xFF1A2A3A), width: 1)),
              ),
              child: Row(
                children: [
                  Icon(
                    hasPersona ? Icons.person : Icons.person_outline,
                    size: 13,
                    color: hasPersona ? const Color(0xFF8A78C8) : const Color(0xFF3A3A5A),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    hasPersona ? '已有用户画像 · 洞察已个性化' : '暂无用户画像',
                    style: TextStyle(
                      color: hasPersona ? const Color(0xFF7A6AB8) : const Color(0xFF3A3A5A),
                      fontSize: 11,
                    ),
                  ),
                  const Spacer(),
                  _updatingPersona
                      ? const SizedBox(
                          width: 14, height: 14,
                          child: CircularProgressIndicator(strokeWidth: 1.5, color: Color(0xFF8A78C8)),
                        )
                      : TextButton(
                          onPressed: _updatePersona,
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF9A88D8),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            minimumSize: Size.zero,
                          ),
                          child: Text(
                            hasPersona ? '更新画像' : 'AI 生成画像',
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _MenuAction { seed, reset, export, insight }
