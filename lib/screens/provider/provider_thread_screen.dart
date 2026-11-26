import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../../models/enums.dart";
import "../../providers/app_providers.dart";
import "../../theme/app_colors.dart";
import "../../theme/app_typography.dart";
import "../../widgets/message_thread.dart";
import "../../widgets/report_thread_button.dart";
import "../../widgets/status_pill.dart";

/// The Sarthi-side counterpart of Meet Your Sarthi: the same thread without the
/// bio, which belongs to the requester-facing framing, showing who they are
/// supporting and the conversation. For an institution request the requester
/// is the institution admin, and a multi-volunteer request is a group thread
/// with sender names shown.
class ProviderThreadScreen extends ConsumerStatefulWidget {
  final String requestId;
  final String currentUserId;

  const ProviderThreadScreen({
    super.key,
    required this.requestId,
    required this.currentUserId,
  });

  @override
  ConsumerState<ProviderThreadScreen> createState() => _ProviderThreadScreenState();
}

class _ProviderThreadScreenState extends ConsumerState<ProviderThreadScreen> {
  // Shows a loading cue as soon as cancelConfirmedRequest is called, instead of
  // waiting for the stream to update.
  bool _cancelling = false;

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Step back from this?"),
        content: const Text(
          "The request will open up again so someone else can take it, "
          "and you won't see it again. If the date is very soon, we'll "
          "also let the institution know.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text("Never mind"),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: AshrayColors.urgent),
            child: const Text("Step back"),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _cancelling = true);
    try {
      await ref.read(firestoreServiceProvider).cancelConfirmedRequest(
            requestId: widget.requestId,
            cancelledByUserId: widget.currentUserId,
          );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Couldn't step back: $e")),
        );
      }
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final requestAsync = ref.watch(requestDetailProvider(widget.requestId));

    return Scaffold(
      appBar: AppBar(
        title: const Text("Message"),
        actions: [
          ReportThreadButton(requestId: widget.requestId, reportedByUserId: widget.currentUserId),
        ],
      ),
      body: SafeArea(
        child: requestAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => _ThreadErrorView(error: e),
          data: (req) {
            if (req == null) return const Center(child: Text("Request not found."));

            return Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  color: AshrayColors.tealLight,
                  child: Row(
                    children: [
                      Consumer(
                        builder: (context, ref, _) {
                          final requesterAsync =
                              ref.watch(userByIdProvider(req.requesterId));
                          return Expanded(
                            child: requesterAsync.when(
                              data: (user) => Text(
                                user?.profile.displayName ?? "Requester",
                                style: AshrayType.cardTitle,
                              ),
                              loading: () => const SizedBox.shrink(),
                              error: (_, __) => const Text("Requester"),
                            ),
                          );
                        },
                      ),
                      StatusPill(status: req.status),
                    ],
                  ),
                ),
                if (req.status == RequestStatus.confirmed ||
                    req.status == RequestStatus.open)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _cancelling
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(
                                  height: 16,
                                  width: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  "Stepping back...",
                                  style: AshrayType.body2.copyWith(color: AshrayColors.inkSoft),
                                ),
                              ],
                            )
                          : TextButton.icon(
                              onPressed: () => _cancel(context, ref),
                              icon: const Icon(Icons.cancel_outlined, size: 18),
                              label: const Text("Step back"),
                              style: TextButton.styleFrom(foregroundColor: AshrayColors.urgent),
                            ),
                    ),
                  ),
                const Divider(height: 1, color: AshrayColors.divider),
                Expanded(
                  child: MessageThread(
                    requestId: widget.requestId,
                    currentUserId: widget.currentUserId,
                    locked: req.isThreadLocked(),
                    showSenderNames: req.isGroup,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A Sarthi opening a stale link to a match they have since stepped back from
/// gets a permission-denied error, because the rules only let the requester
/// and currently picked Sarthis read the request. This shows something a
/// person can make sense of instead of the raw exception text.
class _ThreadErrorView extends StatelessWidget {
  final Object error;

  const _ThreadErrorView({required this.error});

  bool get _looksLikePermissionDenied {
    final message = error.toString().toLowerCase();
    return message.contains("permission-denied") || message.contains("permission_denied");
  }

  @override
  Widget build(BuildContext context) {
    if (_looksLikePermissionDenied) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.link_off_rounded, size: 40, color: AshrayColors.inkFaint),
            const SizedBox(height: 16),
            Text(
              "This match has ended",
              style: AshrayType.cardTitle,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              "You're no longer picked for this request, so this "
              "conversation is no longer open to you.",
              style: AshrayType.body2,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return Center(child: Text("Something went wrong: $error"));
  }
}
