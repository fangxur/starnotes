// SummaryService — 宇宙洞察结果的本地文件缓存
import 'dart:io';
import 'package:path_provider/path_provider.dart';

class SummaryService {
  static Future<String> _filePath() async {
    final dir = await getApplicationSupportDirectory();
    return '${dir.path}/universe_summary.txt';
  }

  /// 读取上次保存的洞察，不存在时返回空字符串
  static Future<String> load() async {
    final path = await _filePath();
    final file = File(path);
    if (!file.existsSync()) return '';
    return file.readAsString();
  }

  /// 保存新的洞察结果
  static Future<void> save(String summary) async {
    final path = await _filePath();
    await File(path).writeAsString(summary);
  }

  /// 是否已有缓存
  static Future<bool> hasCached() async {
    final path = await _filePath();
    final file = File(path);
    if (!file.existsSync()) return false;
    return (await file.readAsString()).trim().isNotEmpty;
  }
}
