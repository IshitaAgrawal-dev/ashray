import "package:flutter/material.dart";

import "../models/enums.dart";
import "../theme/app_colors.dart";
import "../theme/app_typography.dart";

/// "Verified by [Institution]" or "Verified by Ashray". Institution-affiliated
/// Sarthis get the first, which is the faster path and names their
/// institution. Independent Sarthis get the second, after review by the super
/// admin. An unverified provider renders nothing, because no badge is
/// informative in itself and is not an error state.
class VerificationBadge extends StatelessWidget {
  final VerificationTier tier;
  final String? institutionName;

  const VerificationBadge({super.key, required this.tier, this.institutionName});

  @override
  Widget build(BuildContext context) {
    if (tier == VerificationTier.unverified) return const SizedBox.shrink();

    final label = tier == VerificationTier.verifiedByInstitution
        ? "Verified by ${institutionName ?? 'institution'}"
        : "Verified by Ashray";

    return Semantics(
      label: label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: AshrayColors.sageLight,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.verified_rounded, size: 14, color: AshrayColors.sage),
            const SizedBox(width: 5),
            Text(
              label,
              style: AshrayType.caption.copyWith(
                color: AshrayColors.sage,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
