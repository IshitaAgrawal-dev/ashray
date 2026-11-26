import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../../core/coverage_zones.dart";
import "../../models/browse_models.dart";
import "../../models/enums.dart";
import "../../models/provider_model.dart";
import "../../models/sarthi_request_model.dart";
import "../../providers/app_providers.dart";
import "../../theme/app_colors.dart";
import "../../theme/app_typography.dart";
import "../../widgets/log_out_button.dart";
import "open_requests_screen.dart";
import "provider_profile_screen.dart";
import "provider_thread_screen.dart";

/// A Sarthi's home screen. Nothing arrives as a timed offer: the Sarthi looks
/// through the board, raises their hand, and is told when they are picked.
class ProviderHomeScreen extends ConsumerWidget {
  const ProviderHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userAsync = ref.watch(currentUserProvider);
    final providerAsync = ref.watch(currentProviderProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text("Ashray"),
        actions: const [LogOutButton()],
      ),
      body: userAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text("Something went wrong: $e")),
        data: (user) {
          if (user == null) return const Center(child: Text("Please log in again."));

          return providerAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text("Something went wrong: $e")),
            data: (provider) {
              if (provider == null) {
                return const Center(child: Text("Setting up your profile..."));
              }

              return SafeArea(
                child: RefreshIndicator(
                  onRefresh: () async => ref.invalidate(openRequestsProvider),
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _PauseToggle(provider: provider),
                        const SizedBox(height: 12),
                        _ReliabilityCard(score: provider.reliabilityScore),
                        const SizedBox(height: 12),
                        _BrowseCard(provider: provider),
                        const SizedBox(height: 24),
                        _WaitingSection(),
                        Text("Picked for you", style: AshrayType.screenTitle),
                        const SizedBox(height: 12),
                        Consumer(
                          builder: (context, ref, _) {
                            final pickedAsync =
                                ref.watch(requestsForProviderProvider(provider.id));
                            return pickedAsync.when(
                              loading: () =>
                                  const Center(child: CircularProgressIndicator()),
                              error: (e, _) => Text("Couldn't load: $e"),
                              data: (picked) {
                                if (picked.isEmpty) {
                                  return Text(
                                    "Nothing yet. When someone picks you, "
                                    "it shows up here and we'll notify you.",
                                    style: AshrayType.body2,
                                  );
                                }
                                return Column(
                                  children: [
                                    for (final r in picked) ...[
                                      _PickedRequestTile(
                                        request: r,
                                        providerId: provider.id,
                                      ),
                                      const SizedBox(height: 10),
                                    ],
                                  ],
                                );
                              },
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

String _dateLabel(DateTime d) {
  const months = [
    "Jan", "Feb", "Mar", "Apr", "May", "Jun",
    "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
  ];
  final hour12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final meridiem = d.hour < 12 ? "AM" : "PM";
  final minuteStr = d.minute.toString().padLeft(2, "0");
  return "${months[d.month - 1]} ${d.day}, $hour12:$minuteStr $meridiem";
}

/// Persisted pause switch. A paused Sarthi can still browse the board but
/// cannot raise their hand. The server enforces that, not just this UI.
class _PauseToggle extends ConsumerWidget {
  final SarthiProvider provider;

  const _PauseToggle({required this.provider});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final available = !provider.paused;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              available ? Icons.visibility_rounded : Icons.visibility_off_rounded,
              color: available ? AshrayColors.sage : AshrayColors.inkFaint,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    available ? "You're taking requests" : "You're paused",
                    style: AshrayType.cardTitle,
                  ),
                  Text(
                    available
                        ? "You can raise your hand for requests that suit you."
                        : "You can browse, but not respond, until you resume.",
                    style: AshrayType.body2,
                  ),
                ],
              ),
            ),
            Switch(
              value: available,
              onChanged: (v) async {
                try {
                  await ref.read(firestoreServiceProvider).setProviderPaused(
                        providerId: provider.id,
                        paused: !v,
                      );
                  ref.invalidate(openRequestsProvider);
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text("Couldn't update that: $e")),
                    );
                  }
                }
              },
              activeThumbColor: AshrayColors.teal,
            ),
          ],
        ),
      ),
    );
  }
}

/// Entry point to the Sarthi board, plus the profile that decides what
/// counts as a good fit.
class _BrowseCard extends ConsumerWidget {
  final SarthiProvider provider;

  const _BrowseCard({required this.provider});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final boardAsync = ref.watch(openRequestsProvider);
    final goodFits = boardAsync.maybeWhen<int?>(
      data: (board) => board.requests.where((r) => r.fit.isGoodFit).length,
      orElse: () => null,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Open requests", style: AshrayType.cardTitle),
            const SizedBox(height: 4),
            Text(
              goodFits == null
                  ? "Look through who needs support."
                  : goodFits == 0
                      ? "Nothing fits your profile right now. You can still "
                          "look through everything."
                      : "$goodFits ${goodFits == 1 ? 'request fits' : 'requests fit'} "
                          "what you offer.",
              style: AshrayType.body2,
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const OpenRequestsScreen()),
                ),
                icon: const Icon(Icons.search_rounded),
                label: const Text("Browse open requests"),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ProviderProfileScreen(provider: provider),
                  ),
                ),
                icon: const Icon(Icons.tune_rounded),
                label: const Text("Edit what I offer"),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Requests this Sarthi has raised their hand for and not yet been picked on.
/// Derived from the board response, so it only lists requests that are still
/// open.
class _WaitingSection extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final boardAsync = ref.watch(openRequestsProvider);
    final waiting = boardAsync.maybeWhen<List<OpenRequestEntry>>(
      data: (board) => board.requests.where((r) => r.interested).toList(),
      orElse: () => const [],
    );
    if (waiting.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("Waiting to hear back", style: AshrayType.screenTitle),
        const SizedBox(height: 12),
        for (final r in waiting) ...[
          Card(
            child: ListTile(
              title: Text(r.supportType.displayLabel, style: AshrayType.cardTitle),
              subtitle: Text(
                "${_dateLabel(r.datetime)}  ·  ${r.coverageZone.displayLabel}",
                style: AshrayType.body2,
              ),
              trailing: const Icon(Icons.hourglass_top_rounded, color: AshrayColors.marigold),
            ),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 16),
      ],
    );
  }
}

class _ReliabilityCard extends StatelessWidget {
  final double score;

  const _ReliabilityCard({required this.score});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.star_rounded, color: AshrayColors.marigold),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("Reliability score: ${score.toStringAsFixed(1)}", style: AshrayType.cardTitle),
                  const SizedBox(height: 4),
                  Text(
                    "Starts at 5.0. Changes when a confirmed request is "
                    "completed or cancelled late, and it is never hidden from you.",
                    style: AshrayType.body2,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A request this Sarthi has been picked for. "Mark complete" is shown but
/// inert, with a tooltip, because RequestStatus.completed is still reserved
/// and nothing yet confirms that the date actually happened. The two live
/// actions are messaging and stepping back.
class _PickedRequestTile extends ConsumerStatefulWidget {
  final SarthiRequest request;
  final String providerId;

  const _PickedRequestTile({required this.request, required this.providerId});

  @override
  ConsumerState<_PickedRequestTile> createState() => _PickedRequestTileState();
}

class _PickedRequestTileState extends ConsumerState<_PickedRequestTile> {
  // Shows a loading cue as soon as cancelConfirmedRequest is called, instead of
  // waiting for the stream to update.
  bool _cancelling = false;

  Future<void> _stepBack() async {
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
            requestId: widget.request.id,
            cancelledByUserId: widget.providerId,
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
    final r = widget.request;
    final waitingForOthers = r.status == RequestStatus.open;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.supportType.displayLabel, style: AshrayType.cardTitle),
                      Text(
                        "${_dateLabel(r.datetime)}  ·  ${r.coverageZone.displayLabel}",
                        style: AshrayType.body2,
                      ),
                      if (waitingForOthers)
                        Text(
                          "You're picked. ${r.slotsFilled} of ${r.slotsNeeded} spots filled.",
                          style: AshrayType.caption,
                        ),
                    ],
                  ),
                ),
                Tooltip(
                  message: "Available once the request's scheduled time has passed",
                  child: const OutlinedButton(
                    onPressed: null,
                    child: Text("Mark complete"),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_cancelling)
              Row(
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
            else
              Row(
                children: [
                  TextButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ProviderThreadScreen(
                          requestId: r.id,
                          currentUserId: widget.providerId,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                    label: const Text("Message"),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: _stepBack,
                    icon: const Icon(Icons.cancel_outlined, size: 18),
                    label: const Text("Step back"),
                    style: TextButton.styleFrom(foregroundColor: AshrayColors.urgent),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
