import "package:flutter/material.dart";
import "package:flutter/semantics.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../../models/enums.dart";
import "../../models/sarthi_request_model.dart";
import "../../providers/app_providers.dart";
import "../../theme/app_colors.dart";
import "../../theme/app_typography.dart";
import "../../widgets/report_thread_button.dart";
import "../../widgets/skill_tier_chips.dart";
import "../../widgets/status_pill.dart";
import "../../widgets/verification_badge.dart";
import "../../widgets/message_thread.dart";
import "../../widgets/unmet_state_view.dart";
import "../shared/interested_sarthis_screen.dart";

/// The thread between whoever raised a request and the Sarthi (or, for a
/// multi-volunteer institution request, the group of Sarthis) they picked.
/// Before anyone is picked it shows a waiting panel with a way through to the
/// list of Sarthis who have raised their hand.
class MeetYourSarthiScreen extends ConsumerStatefulWidget {
  final String requestId;
  final String currentUserId;

  const MeetYourSarthiScreen({
    super.key,
    required this.requestId,
    required this.currentUserId,
  });

  @override
  ConsumerState<MeetYourSarthiScreen> createState() => _MeetYourSarthiScreenState();
}

class _MeetYourSarthiScreenState extends ConsumerState<MeetYourSarthiScreen> {
  RequestStatus? _lastAnnouncedStatus;

  // Shows a loading cue as soon as cancelConfirmedRequest is called, instead of
  // relying on the stream to update.
  bool _cancelling = false;

  Future<void> _withdraw(BuildContext context, WidgetRef ref, SarthiRequest req) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Withdraw this request?"),
        content: Text(
          req.selectedProviderIds.isNotEmpty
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

    setState(() => _cancelling = true);
    try {
      await ref.read(firestoreServiceProvider).cancelConfirmedRequest(
            requestId: widget.requestId,
            cancelledByUserId: widget.currentUserId,
          );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Couldn't withdraw: $e")),
        );
      }
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  void _openInterested() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => InterestedSarthisScreen(requestId: widget.requestId),
      ),
    );
  }

  Widget _withdrawRow(BuildContext context, WidgetRef ref, SarthiRequest req) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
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
                    "Withdrawing...",
                    style: AshrayType.body2.copyWith(color: AshrayColors.inkSoft),
                  ),
                ],
              )
            : TextButton.icon(
                onPressed: () => _withdraw(context, ref, req),
                icon: const Icon(Icons.cancel_outlined, size: 18),
                label: const Text("Withdraw this request"),
                style: TextButton.styleFrom(foregroundColor: AshrayColors.urgent),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final requestAsync = ref.watch(requestDetailProvider(widget.requestId));

    ref.listen(requestDetailProvider(widget.requestId), (previous, next) {
      next.whenData((request) {
        if (request == null) return;
        if (_lastAnnouncedStatus != null && _lastAnnouncedStatus != request.status) {
          SemanticsService.announce(
            "Status changed to ${StatusPillData.forStatus(request.status).label}",
            TextDirection.ltr,
          );
        }
        _lastAnnouncedStatus = request.status;
      });
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text("Meet your Sarthi"),
        actions: [
          ReportThreadButton(
            requestId: widget.requestId,
            reportedByUserId: widget.currentUserId,
          ),
        ],
      ),
      body: SafeArea(
        child: requestAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text("Something went wrong: $e")),
          data: (req) {
            if (req == null) return const Center(child: Text("Request not found."));

            if (req.status == RequestStatus.unmet) {
              return Padding(
                padding: const EdgeInsets.all(20),
                child: const UnmetStateView(),
              );
            }

            if (req.status == RequestStatus.cancelled) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    "This request was withdrawn.",
                    style: AshrayType.cardTitle,
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }

            if (req.selectedProviderIds.isEmpty) {
              // Open and nobody picked yet. Not a bare spinner: say what is happening and
              // what the person can do about it.
              return Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StatusPill(status: req.status),
                    const SizedBox(height: 16),
                    Text(
                      req.interestCount == 0
                          ? "Your request is on the Sarthi board"
                          : "${req.interestCount} "
                              "${req.interestCount == 1 ? 'Sarthi is' : 'Sarthis are'} "
                              "willing to help",
                      style: AshrayType.screenTitle,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      req.interestCount == 0
                          ? "Sarthis who fit will see it and can raise their "
                              "hand. We'll notify you when someone does."
                          : "Look through who's willing and pick the one you'd like.",
                      style: AshrayType.body2,
                    ),
                    const SizedBox(height: 20),
                    if (req.interestCount > 0)
                      ElevatedButton.icon(
                        onPressed: _openInterested,
                        icon: const Icon(Icons.groups_rounded),
                        label: const Text("See who's willing"),
                      ),
                    _withdrawRow(context, ref, req),
                  ],
                ),
              );
            }

            return Column(
              children: [
                if (req.isGroup)
                  _GroupHeader(request: req)
                else
                  _ProviderHeader(
                    providerId: req.selectedProviderIds.first,
                    status: req.status,
                  ),
                if (req.status == RequestStatus.open &&
                    req.slotsRemaining > 0 &&
                    req.interestCount > 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    child: OutlinedButton.icon(
                      onPressed: _openInterested,
                      icon: const Icon(Icons.group_add_rounded, size: 18),
                      label: Text("Pick more (${req.interestCount} willing)"),
                    ),
                  ),
                if (req.status == RequestStatus.confirmed ||
                    req.status == RequestStatus.open)
                  _withdrawRow(context, ref, req),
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

/// Header for a multi-volunteer request: how many are picked, and who.
class _GroupHeader extends ConsumerWidget {
  final SarthiRequest request;

  const _GroupHeader({required this.request});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      color: AshrayColors.tealLight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  "${request.slotsFilled} of ${request.slotsNeeded} volunteers picked",
                  style: AshrayType.cardTitle,
                ),
              ),
              StatusPill(status: request.status),
            ],
          ),
          const SizedBox(height: 8),
          for (final id in request.selectedProviderIds)
            Consumer(
              builder: (context, ref, _) {
                final userAsync = ref.watch(userByIdProvider(id));
                return Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    userAsync.maybeWhen(
                      data: (user) => user?.profile.displayName ?? "A Sarthi",
                      orElse: () => "...",
                    ),
                    style: AshrayType.body2,
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _ProviderHeader extends ConsumerWidget {
  final String providerId;
  final RequestStatus status;

  const _ProviderHeader({required this.providerId, required this.status});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userAsync = ref.watch(userByIdProvider(providerId));
    final providerAsync = ref.watch(providerByIdProvider(providerId));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      color: AshrayColors.tealLight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Placeholder avatar: there is no photo upload, so a circle with the
          // person's initials stands in for a photo.
          userAsync.when(
            data: (user) => _AvatarPlaceholder(name: user?.profile.displayName ?? "?"),
            loading: () => const _AvatarPlaceholder(name: "?"),
            error: (_, __) => const _AvatarPlaceholder(name: "?"),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                userAsync.when(
                  data: (user) => Text(
                    user?.profile.displayName ?? "Your Sarthi",
                    style: AshrayType.cardTitle,
                  ),
                  loading: () => const SizedBox(
                    height: 18,
                    width: 120,
                    child: LinearProgressIndicator(),
                  ),
                  error: (_, __) => const Text("Your Sarthi", style: AshrayType.cardTitle),
                ),
                const SizedBox(height: 4),
                StatusPill(status: status),
                providerAsync.when(
                  data: (provider) {
                    if (provider == null) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: VerificationBadge(
                        tier: provider.verificationTier,
                        institutionName: provider.verifiedInstitutionName,
                      ),
                    );
                  },
                  loading: () => const SizedBox.shrink(),
                  error: (_, __) => const SizedBox.shrink(),
                ),
                providerAsync.when(
                  data: (provider) {
                    if (provider == null || provider.skillTiers.isEmpty) {
                      return const SizedBox.shrink();
                    }
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: SkillTierChips(
                        tiers: provider.skillTiers.toList(),
                        verified: provider.verifiedSkillTiers,
                      ),
                    );
                  },
                  loading: () => const SizedBox.shrink(),
                  error: (_, __) => const SizedBox.shrink(),
                ),
                providerAsync.when(
                  data: (provider) {
                    if (provider == null || provider.bio.trim().isEmpty) {
                      return const SizedBox.shrink();
                    }
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(provider.bio, style: AshrayType.body2),
                    );
                  },
                  loading: () => const SizedBox.shrink(),
                  error: (_, __) => const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AvatarPlaceholder extends StatelessWidget {
  final String name;

  const _AvatarPlaceholder({required this.name});

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : "?";
    return CircleAvatar(
      radius: 28,
      backgroundColor: AshrayColors.teal,
      child: Text(
        initial,
        style: AshrayType.cardTitle.copyWith(color: Colors.white),
      ),
    );
  }
}
