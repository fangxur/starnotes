import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

// macOS 在开发签名下无法可靠使用系统 Keychain，沿用文件存储方案。
// Android / iOS 使用 flutter_secure_storage（Android Keystore / iOS Keychain）。

class KeychainService {
  static const _keyName = 'aurora_notes_encryption_key';
  static const _storage = FlutterSecureStorage();

  /// 读取存储的加密密钥（Base64 编码），不存在则返回 null
  static Future<String?> readKey() async {
    try {
      if (Platform.isMacOS || Platform.isLinux || Platform.isWindows) {
        return await _readFile();
      }
      final value = await _storage.read(key: _keyName);
      return (value == null || value.trim().isEmpty) ? null : value.trim();
    } catch (e) {
      debugPrint('Failed to read key: $e');
      return null;
    }
  }

  /// 写入/更新加密密钥
  static Future<void> writeKey(String keyB64) async {
    if (Platform.isMacOS || Platform.isLinux || Platform.isWindows) {
      await _writeFile(keyB64);
    } else {
      await _storage.write(key: _keyName, value: keyB64);
    }
  }

  /// 删除密钥（谨慎使用，会导致数据不可解密）
  static Future<void> deleteKey() async {
    if (Platform.isMacOS || Platform.isLinux || Platform.isWindows) {
      await _deleteFile();
    } else {
      await _storage.delete(key: _keyName);
    }
  }

  // ── 桌面端文件存储 ────────────────────────────────────────────────────────

  static Future<File> _getKeyFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/.$_keyName');
  }

  static Future<String?> _readFile() async {
    final file = await _getKeyFile();
    if (await file.exists()) {
      final key = await file.readAsString();
      return key.trim().isEmpty ? null : key.trim();
    }
    return null;
  }

  static Future<void> _writeFile(String keyB64) async {
    final file = await _getKeyFile();
    await file.writeAsString(keyB64);
  }

  static Future<void> _deleteFile() async {
    final file = await _getKeyFile();
    if (await file.exists()) await file.delete();
  }
}
