// PersonaService — 用户画像的本地文件 I/O
//
// 画像以纯文本格式持久化在 {appSupportDir}/user_persona.txt，
// 由 Gemini 分析全部灵感后生成，长期积累更新。
import 'dart:io';
import 'package:path_provider/path_provider.dart';

class PersonaService {
  static Future<String> _personaFilePath() async {
    final dir = await getApplicationSupportDirectory();
    return '${dir.path}/user_persona.txt';
  }

  /// 读取本地画像，不存在时返回空字符串
  static Future<String> loadPersona() async {
    final path = await _personaFilePath();
    final file = File(path);
    if (!file.existsSync()) return '';
    return file.readAsString();
  }

  /// 将 [persona] 写入本地文件
  static Future<void> savePersona(String persona) async {
    final path = await _personaFilePath();
    await File(path).writeAsString(persona);
  }

  /// 是否已有本地画像（文件存在且非空）
  static Future<bool> hasPersona() async {
    final path = await _personaFilePath();
    final file = File(path);
    if (!file.existsSync()) return false;
    final content = await file.readAsString();
    return content.trim().isNotEmpty;
  }
}
