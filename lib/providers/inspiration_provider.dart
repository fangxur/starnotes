// InspirationProvider - Riverpod 状态管理
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:aurora_notes/models/inspiration.dart';
import 'package:aurora_notes/services/keychain_service.dart';
import 'package:aurora_notes/src/rust/api/resonance.dart' as rust;

// ------ Providers ------

/// 当前用于解密的密钥（Base64）
final encryptionKeyProvider = FutureProvider<String>((ref) async {
  return await _getOrCreateKey();
});

/// 所有灵感列表状态
final inspirationsProvider =
    AsyncNotifierProvider<InspirationNotifier, List<Inspiration>>(
  InspirationNotifier.new,
);

/// 回声推荐状态（包含触发推荐的源灵感ID和推荐的回声ID列表）
final echoStateProvider =
    NotifierProvider<EchoStateNotifier, ({int? sourceId, List<int> echoIds})>(EchoStateNotifier.new);

class EchoStateNotifier extends Notifier<({int? sourceId, List<int> echoIds})> {
  @override
  ({int? sourceId, List<int> echoIds}) build() => (sourceId: null, echoIds: []);

  void update(int sourceId, List<int> ids) {
    state = (sourceId: sourceId, echoIds: ids);
  }

  void clear() {
    state = (sourceId: null, echoIds: []);
  }
}

// ------ Helpers ------

Future<String> _getOrCreateKey() async {
  debugPrint('[Aurora] _getOrCreateKey() 开始');
  debugPrint('[Aurora] 正在从 Keychain 读取密钥...');
  var key = await KeychainService.readKey();
  debugPrint('[Aurora] Keychain 读取完成, key=${key != null ? "存在" : "不存在"}');
  if (key == null) {
    debugPrint('[Aurora] 首次运行，正在生成加密密钥...');
    key = await rust.generateEncryptionKey();
    debugPrint('[Aurora] 密钥生成完成，正在写入 Keychain...');
    await KeychainService.writeKey(key);
    debugPrint('[Aurora] ✅ 密钥已写入 Keychain');
  }
  return key;
}

Future<void> _initDb() async {
  debugPrint('[Aurora] _initDb() 开始');
  final dir = await getApplicationSupportDirectory();
  debugPrint('[Aurora] 应用支持目录: ${dir.path}');
  final dbPath = '${dir.path}/aurora_notes.db';
  debugPrint('[Aurora] 正在调用 rust.initDatabase()...');
  try {
    await rust.initDatabase(dbPath: dbPath);
    debugPrint('[Aurora] ✅ 数据库初始化完成');
  } catch (e, stack) {
    debugPrint('[Aurora] ❌ rust.initDatabase 失败: $e');
    debugPrint('[Aurora] ❌ Stack: $stack');
    rethrow;
  }
}

// ------ Notifier ------

class InspirationNotifier extends AsyncNotifier<List<Inspiration>> {
  bool _dbInitialized = false;

  Future<void> _ensureDb() async {
    if (!_dbInitialized) {
      await _initDb();
      _dbInitialized = true;
    }
  }

  @override
  Future<List<Inspiration>> build() async {
    await _ensureDb();
    return await _loadAll();
  }

  Future<List<Inspiration>> _loadAll() async {
    final keyB64 = await ref.read(encryptionKeyProvider.future);
    final raw = await rust.loadInspirations(keyB64: keyB64);
    return raw
        .map((r) => Inspiration(
              id: r.id,
              content: r.content,
              preview: r.preview,
              audioPath: r.audioPath,
              timestamp: r.timestamp,
            ))
        .toList();
  }

  /// 保存新灵感（文字），成功后触发回声检索，返回新灵感 ID
  Future<int> saveInspiration(String content) async {
    await _ensureDb();
    final keyB64 = await ref.read(encryptionKeyProvider.future);
    final id = await rust.saveInspiration(content: content, keyB64: keyB64);
    _triggerEchoSearch(content, id);
    // 直接设置新状态（比 ref.invalidateSelf() 更可靠，无论调用来源是 UI 还是 HTTP handler）
    state = AsyncData(await _loadAll());
    return id;
  }

  /// 保存语音灵感（带音频路径和 STT 转写文字）
  Future<int> saveVoiceInspiration(String content, String audioPath) async {
    await _ensureDb();
    final keyB64 = await ref.read(encryptionKeyProvider.future);
    final id = await rust.saveVoiceInspiration(
      content: content,
      audioPath: audioPath,
      keyB64: keyB64,
    );
    _triggerEchoSearch(content, id);
    state = AsyncData(await _loadAll());
    return id;
  }

  /// 删除灵感
  Future<void> deleteInspiration(int id) async {
    await _ensureDb();
    await rust.deleteInspiration(id: id);
    state = AsyncData(await _loadAll());
  }

  /// 回声反馈
  Future<void> rateEcho(int sourceId, int echoId, bool isHelpful) async {
    await rust.rateEcho(
      sourceId: sourceId,
      echoId: echoId,
      isHelpful: isHelpful,
    );
  }

  void _triggerEchoSearch(String content, int newId) {
    Future(() async {
      try {
        final echoIdList =
            await rust.searchEcho(query: content, excludeId: newId);
        ref.read(echoStateProvider.notifier).update(
            newId, echoIdList.map((e) => e.toInt()).toList());
      } catch (_) {
        // 回声检索失败不阻断主流程
      }
    });
  }

  /// 导出所有灵感为 Markdown
  Future<String> exportToMarkdown() async {
    await _ensureDb();
    final current = state.value ?? [];
    
    final sb = StringBuffer();
    sb.writeln('# 极光笔记 - 我的灵感宇宙\n');
    sb.writeln('*导出时间: ${DateTime.now().toIso8601String().replaceAll('T', ' ').substring(0, 19)}*\n');
    sb.writeln('---\n');
    
    for (final ins in current) {
      sb.writeln('## 星点 #${ins.id}\n');
      sb.writeln('**时间**: ${ins.timestamp}\n');
      sb.writeln('${ins.content}\n');
      sb.writeln('---\n');
    }
    
    final dir = await getDownloadsDirectory();
    if (dir == null) {
      throw Exception('无法找到下载目录');
    }
    
    final filename = 'AuroraNotes_Export_${DateTime.now().millisecondsSinceEpoch}.md';
    // Remove colons from filename to avoid path issues
    final safeFilename = filename.replaceAll(':', '-');
    final file = File('${dir.path}/$safeFilename');
    await file.writeAsString(sb.toString());
    
    debugPrint('[Export] 成功导出到: ${file.path}');
    return file.path;
  }

  /// 重置所有灵感数据（清空星空）
  Future<void> resetAll() async {
    await _ensureDb();
    final current = state.value ?? [];
    debugPrint('[Reset] 开始重置，共 ${current.length} 条灵感...');
    for (final ins in current) {
      await rust.deleteInspiration(id: ins.id);
    }
    ref.read(echoStateProvider.notifier).clear();
    debugPrint('[Reset] 重置完成');
    state = AsyncData(await _loadAll());
  }

  /// 批量注入模拟数据（仅供演示，时间分散到 2025-01-01 至今）
  Future<void> seedPersonaData(List<String> contents) async {
    await _ensureDb();
    final keyB64 = await ref.read(encryptionKeyProvider.future);
    debugPrint('[Seed] 开始注入 ${contents.length} 条模拟数据...');

    final random = DateTime.now().millisecondsSinceEpoch;
    final start = DateTime(2025, 1, 1).millisecondsSinceEpoch;
    final end = DateTime.now().millisecondsSinceEpoch;
    final span = end - start;

    // 为每条内容生成随机时间戳并按时间排序
    final entries = <MapEntry<DateTime, String>>[];
    for (var i = 0; i < contents.length; i++) {
      final ms = start + ((random + i * 31415926) % span).abs();
      entries.add(MapEntry(
        DateTime.fromMillisecondsSinceEpoch(ms),
        contents[i],
      ));
    }
    entries.sort((a, b) => a.key.compareTo(b.key));

    for (final entry in entries) {
      final ts = entry.key.toUtc().toIso8601String();
      await rust.saveInspirationAt(
        content: entry.value,
        keyB64: keyB64,
        timestamp: ts,
      );
    }
    debugPrint('[Seed] 注入完成');
    state = AsyncData(await _loadAll());
  }
}
