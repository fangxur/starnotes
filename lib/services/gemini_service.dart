// GeminiService — Gemini REST API 客户端
//
// TODO: 将 _apiKey 迁移到应用设置页，通过 flutter_secure_storage 存入 macOS Keychain，
//       而不是硬编码在代码里。
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

class GeminiService {
  // 替换为你在 Google AI Studio 申请的新 Key。
  // 当前为占位符 — 填入真实 Key 后单条分析和全局总结功能即可使用。
  static const _apiKey = 'PASTE_YOUR_GEMINI_API_KEY_HERE';

  static const _endpoint =
      'https://generativelanguage.googleapis.com/v1beta/'
      'models/gemini-3-flash-preview:generateContent';

  // ─── 公开 API ─────────────────────────────────────────────────────────────

  /// 根据全部灵感内容生成/更新用户画像
  static Future<String> generatePersona(List<String> contents) {
    if (contents.isEmpty) {
      return Future.value('暂无灵感数据，无法生成画像。');
    }
    final sample = contents.take(80).toList();
    final block = sample
        .asMap()
        .entries
        .map((e) {
          final text = e.value.length > 120
              ? '${e.value.substring(0, 120)}…'
              : e.value;
          return '${e.key + 1}. $text';
        })
        .join('\n');

    final prompt = '''
你是帮助用户深入了解自己的 AI 助手。以下是用户的 ${sample.length} 条灵感与思维碎片（按时间排列）：

$block

请根据这些内容，生成一份关于这位用户的个人画像（200-300字）。画像应包含：
- 可推断的基本身份特征（职业、城市、年龄段、生活状态等）
- 核心性格特点与思维偏好
- 重复出现的关注领域与情绪基调
- 典型的思考方式与表达风格

格式：连贯的第三人称描述，简洁、洞察力强，像一份深度心理档案。
''';
    return _callGemini(prompt);
  }

  /// 对单条灵感进行延伸联想 + 关联回溯 + 行动暗示分析
  /// [persona] 若非空，AI 会结合用户画像给出个性化洞察
  static Future<String> analyzeInspiration(String content, {String persona = ''}) {
    final personaSection = persona.trim().isEmpty
        ? ''
        : '【关于这位用户】\n$persona\n\n';

    final prompt = '''
你是帮助用户深化思考的 AI 助手。

${personaSection}【当前灵感】
「$content」

结合${persona.trim().isEmpty ? '这条灵感' : '对这位用户的了解'}，请用中文给出三个角度的简洁洞察（每点 2-3 句，风格简洁有诗意）：

**延伸联想** — 这个想法可以延伸到哪些方向？
**关联回溯** — 这触及了哪些更深层的思维模式或记忆？
**行动暗示** — 有什么值得探索的下一步？
''';
    return _callGemini(prompt);
  }

  /// 对全部灵感做主题归纳 + 思维模式分析
  /// [persona] 若非空，分析会结合用户画像给出更精准的洞察
  static Future<String> summarizeAll(List<String> contents, {String persona = ''}) {
    if (contents.isEmpty) {
      return Future.value('暂无灵感数据可分析。');
    }
    final sample = contents.take(50).toList();
    final block = sample
        .asMap()
        .entries
        .map((e) {
          final text = e.value.length > 150
              ? '${e.value.substring(0, 150)}…'
              : e.value;
          return '${e.key + 1}. $text';
        })
        .join('\n');

    final personaSection = persona.trim().isEmpty
        ? ''
        : '【关于这位用户】\n$persona\n\n';

    final prompt = '''
你是帮助用户理解自己思维模式的 AI 助手。

${personaSection}以下是 TA 的 ${sample.length} 条灵感碎片（按时间排列）：
$block

请用中文${persona.trim().isEmpty ? '' : '结合用户画像'}给出：

**核心主题**（3-5 个）— 这些想法反复触及的核心主题
**思维模式** — 思考风格、关注点、情绪基调${persona.trim().isEmpty ? '' : '；与画像对比，有何延伸或变化'}
**未被探索的方向** — 哪些方向值得深入挖掘

风格简洁深刻，不要废话。
''';
    return _callGemini(prompt);
  }

  // ─── 内部 HTTP 逻辑 ────────────────────────────────────────────────────────

  static Future<String> _callGemini(String prompt, {int attempt = 0}) async {
    if (_apiKey.startsWith('PASTE_')) {
      throw Exception(
        '请先配置 Gemini API Key：\n'
        '在 lib/services/gemini_service.dart 中将 _apiKey 替换为真实的 Key。\n'
        '可前往 https://aistudio.google.com/app/apikey 申请。',
      );
    }

    final url = Uri.parse('$_endpoint?key=$_apiKey');
    final body = jsonEncode({
      'contents': [
        {
          'parts': [
            {'text': prompt}
          ]
        }
      ],
      'generationConfig': {
        'temperature': 0.7,
        'maxOutputTokens': 1200,
      },
    });

    http.Response response;
    try {
      response = await http
          .post(url, headers: {'Content-Type': 'application/json'}, body: body)
          .timeout(const Duration(seconds: 30));
    } on HandshakeException {
      // macOS App Sandbox 首次建立 TLS 连接时偶发断线，自动重试一次
      if (attempt == 0) return _callGemini(prompt, attempt: 1);
      rethrow;
    } on SocketException {
      if (attempt == 0) return _callGemini(prompt, attempt: 1);
      rethrow;
    }

    if (response.statusCode != 200) {
      final msg = _extractErrorMessage(response.body);
      throw Exception('Gemini API 错误 (${response.statusCode})：$msg');
    }

    final data = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final text = data['candidates']?[0]?['content']?['parts']?[0]?['text'];
    if (text == null) {
      throw Exception('Gemini 返回格式异常，请重试。');
    }
    return text as String;
  }

  static String _extractErrorMessage(String body) {
    try {
      final data = jsonDecode(body) as Map<String, dynamic>;
      return data['error']?['message'] as String? ?? body;
    } catch (_) {
      return body.length > 200 ? '${body.substring(0, 200)}…' : body;
    }
  }
}
