import "package:flutter/material.dart";

import "../models/enums.dart";
import "../theme/app_colors.dart";
import "../theme/app_typography.dart";

/// One chip per skill tier. A tier an admin has verified shows a check and
/// reads "Interpretation, verified" to a screen reader; an unverified tier is
/// plain. Used on the interested-Sarthis list, the roster and the Sarthi's own
/// profile.
class SkillTierChips extends StatelessWidget {
  final List<SkillTier> tiers;
  final List<SkillTier> verified;

  const SkillTierChips({super.key, required this.tiers, this.verified = const []});

  @override
  Widget build(BuildContext context) {
    if (tiers.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final tier in tiers)
          _TierChip(tier: tier, isVerified: verified.contains(tier)),
      ],
    );
  }
}

class _TierChip extends StatelessWidget {
  final SkillTier tier;
  final bool isVerified;

  const _TierChip({required this.tier, required this.isVerified});

  @override
  Widget build(BuildContext context) {
    final foreground = isVerified ? AshrayColors.sage : AshrayColors.inkSoft;
    return Semantics(
      label: isVerified
          ? "${tier.displayLabel}, verified"
          : "${tier.displayLabel}, not yet verified",
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isVerified ? AshrayColors.sageLight : AshrayColors.paperDim,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isVerified) ...[
              Icon(Icons.verified_rounded, size: 13, color: foreground),
              const SizedBox(width: 4),
            ],
            Text(
              tier.displayLabel,
              style: AshrayType.caption.copyWith(
                color: foreground,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Good fit for you", "Might fit" or "Outside what you offer", with the reason
/// when it is not a clean match. Colour is never the only signal: every state
/// has its own label and icon.
class FitChip extends StatelessWidget {
  final FitLevel level;

  const FitChip({super.key, required this.level});

  @override
  Widget build(BuildContext context) {
    final (label, icon, background, foreground) = switch (level) {
      FitLevel.strong => (
          "Good fit for you",
          Icons.thumb_up_alt_rounded,
          AshrayColors.sageLight,
          AshrayColors.sage,
        ),
      FitLevel.possible => (
          "Might fit",
          Icons.help_outline_rounded,
          AshrayColors.amberLight,
          AshrayColors.marigoldDark,
        ),
      FitLevel.unlikely => (
          "Outside what you offer",
          Icons.block_rounded,
          AshrayColors.paperDim,
          AshrayColors.inkSoft,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: foreground),
          const SizedBox(width: 5),
          Text(
            label,
            style: AshrayType.caption.copyWith(
              color: foreground,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
