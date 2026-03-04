// PersonaProvider — 用户画像状态管理
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:aurora_notes/services/persona_service.dart';

class PersonaNotifier extends AsyncNotifier<String> {
  @override
  Future<String> build() => PersonaService.loadPersona();

  /// 保存新画像并刷新状态
  Future<void> setPersona(String text) async {
    await PersonaService.savePersona(text);
    state = AsyncValue.data(text);
  }
}

final personaProvider =
    AsyncNotifierProvider<PersonaNotifier, String>(PersonaNotifier.new);
