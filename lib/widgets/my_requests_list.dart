import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../models/enums.dart";
import "../models/sarthi_request_model.dart";
import "../providers/app_providers.dart";
import "../screens/requester/meet_your_sarthi_screen.dart";
import "../screens/shared/interested_sarthis_screen.dart";
import "../theme/app_colors.dart";
import "../theme/app_typography.dart";
import "request_status_card.dart";

/// The list of requests a person has raised, with the actions for each: see
/// who is willing, open the thread, withdraw. Shared by the requester home
/// screen and the institution admin's "Your requests" screen, since both raise
/// requests and both pick from interested Sarthis. Only the empty-state
/// wording differs.
class MyRequestsList extends ConsumerStatefulWidget {
  final String userId;
  final String emptyMessage;

  const MyRequestsList({super.key, required this.userId, required this.emptyMessage});

  @override
  ConsumerState<MyRequestsList> createState() => _MyRequestsListState();
}

class _MyRequestsListState extends ConsumerState<MyRequestsList> {
  // Shows a loading cue as soon as cancelConfirmedRequest is called, instead of
  // waiting for the stream to reflect the new status.
  final Set<String> _cancellingRequestIds = {};

  Future<void> _withdraw(String requestId, {required bool hasPickedSarthi}) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Withdraw this request?"),
        content: Text(
          hasPickedSarthi
              ? "It will be taken off the Sarthi board and anyone you've "
                  "picked will be told it's off."
              : "It will be taken off the Sarthi board and nobody else "
                  "can respond to it.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text("Keep it"),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: AshrayColors.urgent),
            child: const Text("Withdraw"),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _cancellingRequestIds.add(requestId));
    try {
      await ref.read(firestoreServiceProvider).cancelConfirmedRequest(
            requestId: requestId,
            cancelledByUserId: widget.userId,
          );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Couldn't withdraw: $e")),
        );
      }
    } finally {
      if (mounted) setState(() => _cancellingRequestIds.remove(requestId));
    }
  }

  void _openThread(SarthiRequest r) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MeetYourSarthiScreen(
          requestId: r.id,
          currentUserId: widget.userId,
        ),
      ),
    );
  }

  void _openInterested(SarthiRequest r) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => InterestedSarthisScreen(requestId: r.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final requestsAsync = ref.watch(requesterActiveRequestsProvider(widget.userId));

    return requestsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Text("Couldn't load your requests: $e"),
      data: (requests) {
        if (requests.isEmpty) {
          return Text(widget.emptyMessage, style: AshrayType.body2);
        }
        return Column(
          children: [
            for (final r in requests) ...[
              RequestStatusCard(
                request: r,
                onTap: r.selectedProviderIds.isNotEmpty &&
                        (r.status == RequestStatus.confirmed ||
                            r.status == RequestStatus.open)
                    ? () => _openThread(r)
                    : null,
                onReviewInterested: r.status == RequestStatus.open
                    ? () => _openInterested(r)
                    : null,
                onCancel: (r.status == RequestStatus.open ||
                        r.status == RequestStatus.confirmed)
                    ? () => _withdraw(
                          r.id,
                          hasPickedSarthi: r.selectedProviderIds.isNotEmpty,
                        )
                    : null,
                isCancelling: _cancellingRequestIds.contains(r.id),
              ),
              const SizedBox(height: 12),
            ],
          ],
        );
      },
    );
  }
}
