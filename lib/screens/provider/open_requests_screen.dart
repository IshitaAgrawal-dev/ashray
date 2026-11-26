import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../../core/coverage_zones.dart";
import "../../models/browse_models.dart";
import "../../models/enums.dart";
import "../../providers/app_providers.dart";
import "../../theme/app_colors.dart";
import "../../theme/app_typography.dart";
import "../../widgets/skill_tier_chips.dart";

/// The Sarthi board: every open request this Sarthi can see, with the ones
/// that suit them highlighted. Nothing is assigned or timed. A Sarthi reads,
/// chooses and raises their hand; the person who raised the request picks.
class OpenRequestsScreen extends ConsumerStatefulWidget {
  const OpenRequestsScreen({super.key});

  @override
  ConsumerState<OpenRequestsScreen> createState() => _OpenRequestsScreenState();
}

class _OpenRequestsScreenState extends ConsumerState<OpenRequestsScreen> {
  bool _goodFitsOnly = true;
  final Set<String> _busyRequestIds = {};

  static String _dateLabel(DateTime d) {
    const months = [
      "Jan", "Feb", "Mar", "Apr", "May", "Jun",
      "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
    ];
    final hour12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final meridiem = d.hour < 12 ? "AM" : "PM";
    final minuteStr = d.minute.toString().padLeft(2, "0");
    return "${months[d.month - 1]} ${d.day}, $hour12:$minuteStr $meridiem";
  }

  Future<void> _toggleInterest(OpenRequestEntry entry) async {
    setState(() => _busyRequestIds.add(entry.requestId));
    try {
      final service = ref.read(firestoreServiceProvider);
      if (entry.interested) {
        await service.withdrawInterest(entry.requestId);
      } else {
        await service.expressInterest(entry.requestId);
      }
      ref.invalidate(openRequestsProvider);
      if (mounted && !entry.interested) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("You've raised your hand. You'll hear back if you're picked."),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Couldn't update that: $e")),
        );
        // The request may have been filled or withdrawn in the meantime.
        ref.invalidate(openRequestsProvider);
      }
    } finally {
      if (mounted) setState(() => _busyRequestIds.remove(entry.requestId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final boardAsync = ref.watch(openRequestsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text("Open requests")),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async => ref.invalidate(openRequestsProvider),
          child: boardAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(20),
              children: [
                Text("Couldn't load requests: $e", style: AshrayType.body2),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => ref.invalidate(openRequestsProvider),
                  child: const Text("Try again"),
                ),
              ],
            ),
            data: (board) {
              final goodFitCount =
                  board.requests.where((r) => r.fit.isGoodFit).length;
              final shown = _goodFitsOnly
                  ? board.requests.where((r) => r.fit.isGoodFit).toList()
                  : board.requests;

              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                children: [
                  if (board.paused) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AshrayColors.amberLight,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        "You're paused, so you can look but not respond. "
                        "Resume from your home screen when you're ready.",
                        style: AshrayType.body2.copyWith(color: AshrayColors.marigoldDark),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  Text(
                    goodFitCount == 0
                        ? "No good fits right now"
                        : "$goodFitCount ${goodFitCount == 1 ? 'request fits' : 'requests fit'} you",
                    style: AshrayType.screenTitle,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "A good fit offers what you do, in an area you cover, "
                    "at a time you're free.",
                    style: AshrayType.body2,
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text("Good fits"),
                        selected: _goodFitsOnly,
                        onSelected: (_) => setState(() => _goodFitsOnly = true),
                        selectedColor: AshrayColors.tealLight,
                      ),
                      ChoiceChip(
                        label: Text("Everything (${board.requests.length})"),
                        selected: !_goodFitsOnly,
                        onSelected: (_) => setState(() => _goodFitsOnly = false),
                        selectedColor: AshrayColors.tealLight,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (shown.isEmpty)
                    Text(
                      _goodFitsOnly && board.requests.isNotEmpty
                          ? "Nothing matches your profile yet. Switch to "
                              "Everything to see the rest, or update what "
                              "you offer."
                          : "No open requests right now. Pull down to refresh.",
                      style: AshrayType.body2,
                    )
                  else
                    for (final entry in shown) ...[
                      _RequestCard(
                        entry: entry,
                        dateLabel: _dateLabel(entry.datetime),
                        busy: _busyRequestIds.contains(entry.requestId),
                        onToggleInterest: () => _toggleInterest(entry),
                      ),
                      const SizedBox(height: 12),
                    ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  final OpenRequestEntry entry;
  final String dateLabel;
  final bool busy;
  final VoidCallback onToggleInterest;

  const _RequestCard({
    required this.entry,
    required this.dateLabel,
    required this.busy,
    required this.onToggleInterest,
  });

  /// Why a "might fit" request is not a clean match, in plain words.
  List<String> get _caveats => [
        if (entry.fit.offersType && !entry.fit.coversZone)
          "This area isn't one of yours",
        if (entry.fit.availability == AvailabilityFit.outside)
          "Outside the hours you've listed",
      ];

  @override
  Widget build(BuildContext context) {
    final tier = entry.supportType.requiredTier;
    final isInstitution = entry.origin == RequestOrigin.institution;

    return Semantics(
      container: true,
      label: "${entry.supportType.displayLabel} needed $dateLabel at "
          "${entry.coverageZone.displayLabel}",
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AshrayColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: entry.fit.isGoodFit ? AshrayColors.sage : AshrayColors.divider,
            width: entry.fit.isGoodFit ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(entry.supportType.displayLabel, style: AshrayType.cardTitle),
                ),
                FitChip(level: entry.fit.level),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              "$dateLabel  ·  ${entry.coverageZone.displayLabel}",
              style: AshrayType.body2,
            ),
            if (isInstitution) ...[
              const SizedBox(height: 10),
              Text(
                "From ${entry.institutionName ?? 'an institution'}"
                " · ${entry.slotsRemaining} of ${entry.slotsNeeded} "
                "${entry.slotsNeeded == 1 ? 'spot' : 'spots'} open",
                style: AshrayType.body2.copyWith(fontWeight: FontWeight.w600),
              ),
              if (entry.note != null && entry.note!.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(entry.note!, style: AshrayType.body2),
              ],
            ],
            if (tier != null) ...[
              const SizedBox(height: 10),
              SkillTierChips(tiers: [tier]),
            ],
            if (_caveats.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final caveat in _caveats)
                Text(
                  caveat,
                  style: AshrayType.caption.copyWith(color: AshrayColors.marigoldDark),
                ),
            ],
            if (entry.interestCount > 0) ...[
              const SizedBox(height: 8),
              Text(
                "${entry.interestCount} ${entry.interestCount == 1 ? 'Sarthi has' : 'Sarthis have'} "
                "raised their hand",
                style: AshrayType.caption,
              ),
            ],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: entry.interested
                  ? OutlinedButton.icon(
                      onPressed: busy ? null : onToggleInterest,
                      icon: const Icon(Icons.check_circle_rounded, size: 18),
                      label: Text(busy ? "Updating..." : "You're interested · Withdraw"),
                    )
                  : ElevatedButton(
                      onPressed: (busy || !entry.canExpressInterest) ? null : onToggleInterest,
                      child: busy
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(
                              entry.fit.level == FitLevel.unlikely
                                  ? "Not something you offer"
                                  : "I'm interested",
                            ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
