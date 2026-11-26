import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../../models/browse_models.dart";
import "../../models/enums.dart";
import "../../providers/app_providers.dart";
import "../../theme/app_colors.dart";
import "../../theme/app_typography.dart";
import "../../widgets/skill_tier_chips.dart";
import "../../widgets/verification_badge.dart";

/// The Sarthis who have raised their hand for a request, best fit first, each
/// with a button to pick them. Used by a requester for their own request and
/// by an institution admin for an institution request: it is the same screen
/// and the same server call, since getInterestedSarthis only answers whoever
/// raised the request. Picking is the one step that commits anyone. For a
/// multi-volunteer request the person keeps picking until every spot is
/// filled.
class InterestedSarthisScreen extends ConsumerStatefulWidget {
  final String requestId;

  const InterestedSarthisScreen({super.key, required this.requestId});

  @override
  ConsumerState<InterestedSarthisScreen> createState() =>
      _InterestedSarthisScreenState();
}

class _InterestedSarthisScreenState extends ConsumerState<InterestedSarthisScreen> {
  String? _pickingProviderId;

  Future<void> _pick(InterestedSarthi sarthi, InterestedResult result) async {
    setState(() => _pickingProviderId = sarthi.providerId);
    try {
      await ref.read(firestoreServiceProvider).selectSarthi(
            requestId: widget.requestId,
            providerId: sarthi.providerId,
          );
      if (!mounted) return;

      final stillNeeded = result.slotsRemaining - 1;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            stillNeeded > 0
                ? "${sarthi.displayName} is picked. $stillNeeded more to go."
                : "${sarthi.displayName} is picked. Your request is confirmed.",
          ),
        ),
      );

      if (stillNeeded > 0) {
        ref.invalidate(interestedSarthisProvider(widget.requestId));
      } else {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Couldn't pick ${sarthi.displayName}: $e")),
        );
        ref.invalidate(interestedSarthisProvider(widget.requestId));
      }
    } finally {
      if (mounted) setState(() => _pickingProviderId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final resultAsync = ref.watch(interestedSarthisProvider(widget.requestId));

    return Scaffold(
      appBar: AppBar(title: const Text("Who's willing to help")),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async =>
              ref.invalidate(interestedSarthisProvider(widget.requestId)),
          child: resultAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(20),
              children: [
                Text("Couldn't load this: $e", style: AshrayType.body2),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () =>
                      ref.invalidate(interestedSarthisProvider(widget.requestId)),
                  child: const Text("Try again"),
                ),
              ],
            ),
            data: (result) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    result.slotsNeeded > 1
                        ? "${result.slotsFilled} of ${result.slotsNeeded} "
                            "volunteers picked"
                        : "Pick the Sarthi you'd like",
                    style: AshrayType.screenTitle,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    "Best fit first. Nobody is confirmed until you pick them.",
                    style: AshrayType.body2,
                  ),
                  const SizedBox(height: 20),
                  if (result.interested.isEmpty)
                    Text(
                      "Nobody is waiting right now. Pull down to refresh, "
                      "or check back soon.",
                      style: AshrayType.body2,
                    )
                  else
                    for (final sarthi in result.interested) ...[
                      _SarthiCard(
                        sarthi: sarthi,
                        picking: _pickingProviderId == sarthi.providerId,
                        disabled: _pickingProviderId != null,
                        onPick: () => _pick(sarthi, result),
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

class _SarthiCard extends StatelessWidget {
  final InterestedSarthi sarthi;
  final bool picking;
  final bool disabled;
  final VoidCallback onPick;

  const _SarthiCard({
    required this.sarthi,
    required this.picking,
    required this.disabled,
    required this.onPick,
  });

  /// Plain-language reasons this is not a clean match, shown only when there are
  /// some.
  List<String> get _caveats => [
        if (!sarthi.fit.coversZone) "Doesn't usually cover this area",
        if (sarthi.fit.availability == AvailabilityFit.outside)
          "Their listed hours don't include this time",
        if (sarthi.fit.availability == AvailabilityFit.unset)
          "Hasn't listed their availability yet",
      ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AshrayColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AshrayColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: AshrayColors.teal,
                child: Text(
                  sarthi.displayName.trim().isNotEmpty
                      ? sarthi.displayName.trim()[0].toUpperCase()
                      : "?",
                  style: AshrayType.cardTitle.copyWith(color: Colors.white),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(sarthi.displayName, style: AshrayType.cardTitle),
                    Text(
                      "Reliability ${sarthi.reliabilityScore.toStringAsFixed(1)}",
                      style: AshrayType.caption,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              VerificationBadge(
                tier: sarthi.verificationTier,
                institutionName: sarthi.verifiedInstitutionName,
              ),
              if (sarthi.fit.isGoodFit) const FitChip(level: FitLevel.strong),
            ],
          ),
          const SizedBox(height: 10),
          SkillTierChips(
            tiers: sarthi.skillTiers,
            verified: sarthi.verifiedSkillTiers,
          ),
          const SizedBox(height: 8),
          Text(
            sarthi.supportTypes.map((t) => t.shortLabel).join(", "),
            style: AshrayType.body2,
          ),
          if (sarthi.bio.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(sarthi.bio, style: AshrayType.body2),
          ],
          if (_caveats.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final caveat in _caveats)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  caveat,
                  style: AshrayType.caption.copyWith(color: AshrayColors.marigoldDark),
                ),
              ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: disabled ? null : onPick,
              child: picking
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Text("Pick ${sarthi.displayName}"),
            ),
          ),
        ],
      ),
    );
  }
}
