import "package:flutter/material.dart";
import "package:flutter/semantics.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../models/message_model.dart";
import "../providers/app_providers.dart";
import "../theme/app_colors.dart";
import "../theme/app_typography.dart";

/// The in-app message thread between a requester and a Sarthi. It is embedded
/// rather than a Scaffold so the requester-side and provider-side screens can
/// each wrap it with their own app bar and header. No phone numbers are
/// exchanged; this is the only channel.
class MessageThread extends ConsumerStatefulWidget {
  final String requestId;
  final String currentUserId;
  final bool locked;

  /// Group threads (a multi-volunteer institution request) show who sent each
  /// message; a one-to-one thread does not need to.
  final bool showSenderNames;

  const MessageThread({
    super.key,
    required this.requestId,
    required this.currentUserId,
    required this.locked,
    this.showSenderNames = false,
  });

  @override
  ConsumerState<MessageThread> createState() => _MessageThreadState();
}

class _MessageThreadState extends ConsumerState<MessageThread> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  int _lastKnownCount = 0;
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || widget.locked) return;
    setState(() => _sending = true);
    try {
      await ref.read(firestoreServiceProvider).sendMessage(
            requestId: widget.requestId,
            senderId: widget.currentUserId,
            text: text,
          );
      _controller.clear();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _announceNewMessage(List<ThreadMessage> messages) {
    if (_lastKnownCount == 0) {
      _lastKnownCount = messages.length;
      return;
    }
    if (messages.length > _lastKnownCount) {
      final newest = messages.last;
      if (newest.isSystemMessage) {
        // System notices (a Sarthi stepping back, for example) matter to everyone in
        // the thread, not just the other party, so they are always announced.
        SemanticsService.announce(newest.text, TextDirection.ltr);
      } else if (newest.senderId != widget.currentUserId) {
        // Same live-region treatment as status changes, so a screen-reader user is
        // told a message arrived instead of having to find it from a silent badge.
        SemanticsService.announce(
          "New message: ${newest.text}",
          TextDirection.ltr,
        );
      }
    }
    _lastKnownCount = messages.length;
  }

  @override
  Widget build(BuildContext context) {
    final messagesAsync = ref.watch(messagesProvider(widget.requestId));

    ref.listen(messagesProvider(widget.requestId), (previous, next) {
      next.whenData(_announceNewMessage);
    });

    return Column(
      children: [
        Expanded(
          child: messagesAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text("Couldn't load messages: $e")),
            data: (messages) {
              if (messages.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      "Say hello. Nothing here yet.",
                      style: AshrayType.body2,
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (_scrollController.hasClients) {
                  _scrollController.jumpTo(
                    _scrollController.position.maxScrollExtent,
                  );
                }
              });
              return ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.all(16),
                itemCount: messages.length,
                itemBuilder: (context, index) {
                  final m = messages[index];

                  if (m.isSystemMessage) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          const Expanded(child: Divider(color: AshrayColors.divider)),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Text(
                              m.text,
                              textAlign: TextAlign.center,
                              style: AshrayType.caption,
                            ),
                          ),
                          const Expanded(child: Divider(color: AshrayColors.divider)),
                        ],
                      ),
                    );
                  }

                  final isMine = m.senderId == widget.currentUserId;
                  return Align(
                    alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.75,
                      ),
                      decoration: BoxDecoration(
                        color: isMine ? AshrayColors.teal : AshrayColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: isMine ? null : Border.all(color: AshrayColors.divider),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (widget.showSenderNames &&
                              !isMine &&
                              m.senderId != null)
                            _SenderName(userId: m.senderId!),
                          Text(
                            m.text,
                            style: AshrayType.body1.copyWith(
                              color: isMine ? Colors.white : AshrayColors.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
        if (widget.locked)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            color: AshrayColors.paperDim,
            child: Text(
              "This conversation is now read-only.",
              style: AshrayType.caption,
              textAlign: TextAlign.center,
            ),
          )
        else
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(hintText: "Write a message"),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.send_rounded),
                    style: IconButton.styleFrom(backgroundColor: AshrayColors.teal),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Name shown above a message in a group thread. Reads the public user
/// document, which any signed-in user can read.
class _SenderName extends ConsumerWidget {
  final String userId;

  const _SenderName({required this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userAsync = ref.watch(userByIdProvider(userId));
    final name = userAsync.maybeWhen(
      data: (user) => user?.profile.displayName ?? "Someone",
      orElse: () => "",
    );
    if (name.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Text(
        name,
        style: AshrayType.caption.copyWith(
          color: AshrayColors.teal,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
