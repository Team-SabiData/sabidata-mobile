import 'api_client.dart';

/// Prompts de contribution : phrase à enregistrer pour un clip.
/// Backend : GET /api/prompts/next?lang=X&dialect=Y
class PromptsApi {
  final ApiClient _client;
  PromptsApi([ApiClient? client]) : _client = client ?? ApiClient();

  /// GET /api/prompts/next — prochain prompt pour une langue/dialecte.
  /// Retourne { id, text, language, dialect, ... } ou null si aucun.
  Future<Map<String, dynamic>?> next({required String lang, String? dialect}) async {
    final params = <String, String>{'lang': lang};
    if (dialect != null) params['dialect'] = dialect;
    final qs = params.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&');
    final data = await _client.get('/api/prompts/next?$qs');
    if (data == null) return null;
    return Map<String, dynamic>.from(data as Map);
  }
}
