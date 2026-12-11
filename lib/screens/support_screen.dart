import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_theme.dart';
import '../widgets/motif_header.dart';
import '../widgets/app_body.dart';
import '../widgets/app_feedback.dart';
import '../widgets/primary_button.dart';
import '../widgets/state_views.dart';
import '../data/api/support_api.dart';
import '../data/api/api_exception.dart';

/// Chat support — conversations avec le staff SabiData.
/// Backend : /api/support/* (polling REST, pas de websocket).
class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  final SupportApi _api = SupportApi();
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();

  Map<String, dynamic>? _conversation;
  List<Map<String, dynamic>> _messages = [];
  bool _loading = true;
  bool _sending = false;
  bool _closed = false;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    try {
      // Essaie de récupérer la conversation courante, sinon en ouvre une
      var conv = await _api.getCurrentConversation();
      conv ??= await _api.openConversation();
      if (!mounted) return;
      setState(() {
        _conversation = conv;
        _closed = conv?['status'] == 'closed';
        _loading = false;
      });
      if (conv != null) {
        await _loadMessages(conv['id'] as String);
        _startPolling(conv['id'] as String);
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showAppSnack(context, e.message);
      }
    }
  }

  Future<void> _loadMessages(String convId) async {
    try {
      final msgs = await _api.getMessages(convId, limit: 50);
      if (mounted) {
        setState(() => _messages = msgs);
        _scrollToBottom();
      }
      // Accusé de lecture
      _api.markRead(convId).catchError((_) {});
    } catch (_) {}
  }

  void _startPolling(String convId) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted && !_closed) _loadMessages(convId);
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending || _closed) return;
    final convId = _conversation?['id'] as String?;
    if (convId == null) return;

    setState(() => _sending = true);
    _input.clear();
    try {
      final msg = await _api.sendMessage(convId, text);
      if (mounted) {
        setState(() => _messages = [..._messages, msg]);
        _scrollToBottom();
      }
    } on ApiException catch (e) {
      if (mounted) showAppSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _close() async {
    final convId = _conversation?['id'] as String?;
    if (convId == null) return;
    try {
      await _api.closeConversation(convId);
      if (mounted) {
        setState(() => _closed = true);
        showAppSnack(context, 'Conversation clôturée.');
      }
    } on ApiException catch (e) {
      if (mounted) showAppSnack(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: AppBody(
        child: Column(
          children: [
            MotifHeader(
              motif: 'assets/motifs/motif_voix.png',
              title: 'Support',
              height: 128,
              onBack: () => context.canPop() ? context.pop() : context.go('/dashboard'),
              trailing: _conversation != null && !_closed
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                      onPressed: _close,
                      tooltip: 'Clôturer',
                    )
                  : null,
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _messages.isEmpty && !_closed
                      ? const AppEmptyState(
                          icon: Icons.chat_bubble_outline_rounded,
                          title: 'Posez votre question',
                          message: 'Décrivez votre problème ou question. Notre équipe vous répondra rapidement.',
                        )
                      : ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                          itemCount: _messages.length,
                          itemBuilder: (ctx, i) => _MessageBubble(
                            message: _messages[i],
                            isUser: _messages[i]['senderRole'] == 'user',
                          ),
                        ),
            ),
            if (_closed)
              Container(
                padding: const EdgeInsets.all(16),
                color: AppColors.surface,
                child: const Text(
                  'Cette conversation est clôturée. Vous pouvez en ouvrir une nouvelle.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                ),
              )
            else
              _InputBar(
                controller: _input,
                sending: _sending,
                onSend: _send,
              ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final Map<String, dynamic> message;
  final bool isUser;

  const _MessageBubble({required this.message, required this.isUser});

  @override
  Widget build(BuildContext context) {
    final body = message['body'] as String? ?? '';
    final createdAt = message['createdAt'] as String?;
    String time = '';
    if (createdAt != null) {
      try {
        final d = DateTime.parse(createdAt).toLocal();
        time = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
      } catch (_) {}
    }

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
        decoration: BoxDecoration(
          color: isUser ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isUser ? 16 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 16),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              body,
              style: TextStyle(
                fontSize: 14,
                color: isUser ? Colors.white : AppColors.textPrimary,
                height: 1.4,
              ),
            ),
            if (time.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                time,
                style: TextStyle(
                  fontSize: 10,
                  color: isUser ? Colors.white.withValues(alpha: 0.7) : AppColors.textMuted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  final TextEditingController controller;
  final bool sending;
  final VoidCallback onSend;

  const _InputBar({required this.controller, required this.sending, required this.onSend});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      color: AppColors.surface,
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              maxLines: null,
              maxLength: 4000,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: 'Écrivez votre message…',
                hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 14),
                filled: true,
                fillColor: AppColors.bg,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                counterText: '',
              ),
              onSubmitted: (_) => onSend(),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: sending ? null : onSend,
            child: Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                color: sending ? AppColors.textMuted : AppColors.primary,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
            ),
          ),
        ],
      ),
    );
  }
}
