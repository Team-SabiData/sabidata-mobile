import 'api_client.dart';

/// Support mobile : conversations avec le staff SabiData.
/// Backend : /api/support/* (auth requise, préfixe /api ajouté par ApiClient).
class SupportApi {
  final ApiClient _client;
  SupportApi([ApiClient? client]) : _client = client ?? ApiClient();

  /// GET /api/support/conversation — état courant (ou null si aucune).
  Future<Map<String, dynamic>?> getCurrentConversation() async {
    final data = await _client.get('/api/support/conversation');
    if (data == null) return null;
    return Map<String, dynamic>.from(data as Map);
  }

  /// POST /api/support/conversations — ouvre (ou réutilise) la conversation.
  /// Idempotent : si une conversation est déjà ouverte, la renvoie.
  /// Retourne { conversation: {...} }.
  Future<Map<String, dynamic>> openConversation({String? clipId, String? subject}) async {
    final body = <String, dynamic>{};
    if (clipId != null) body['clipId'] = clipId;
    if (subject != null) body['subject'] = subject;
    final data = await _client.post('/api/support/conversations', body);
    return Map<String, dynamic>.from((data as Map)['conversation'] as Map);
  }

  /// GET /api/support/conversations/:id/messages — historique paginé.
  /// Params : after (id cursor), before, limit.
  /// Retourne { messages: [...] }.
  Future<List<Map<String, dynamic>>> getMessages(
    String conversationId, {
    String? after,
    String? before,
    int limit = 50,
  }) async {
    final params = <String, String>{'limit': limit.toString()};
    if (after != null) params['after'] = after;
    if (before != null) params['before'] = before;
    final qs = params.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&');
    final data = await _client.get('/api/support/conversations/$conversationId/messages?$qs');
    final list = (data as Map)['messages'] as List? ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  /// POST /api/support/conversations/:id/messages — envoie un message.
  /// Body : { body: string } (1–4000 chars). Retourne { message: {...} }.
  Future<Map<String, dynamic>> sendMessage(String conversationId, String body) async {
    final data = await _client.post(
      '/api/support/conversations/$conversationId/messages',
      {'body': body},
    );
    return Map<String, dynamic>.from((data as Map)['message'] as Map);
  }

  /// POST /api/support/conversations/:id/read — accusé de lecture.
  Future<void> markRead(String conversationId) async {
    await _client.post('/api/support/conversations/$conversationId/read', {});
  }

  /// POST /api/support/conversations/:id/close — clôture la conversation.
  /// Retourne { conversation: {...} }.
  Future<Map<String, dynamic>> closeConversation(String conversationId) async {
    final data = await _client.post('/api/support/conversations/$conversationId/close', {});
    return Map<String, dynamic>.from((data as Map)['conversation'] as Map);
  }
}
