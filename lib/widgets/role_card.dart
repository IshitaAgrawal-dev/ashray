import "package:flutter/material.dart";

import "../theme/app_colors.dart";
import "../theme/app_typography.dart";

class RoleCard extends StatelessWidget {
  final String title;
  final String description;
  final IconData icon;
  final VoidCallback onTap;

  const RoleCard({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: "$title. $description",
      child: Material(
        color: AshrayColors.surface,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 88),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AshrayColors.divider),
            ),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: const BoxDecoration(
                    color: AshrayColors.tealLight,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: AshrayColors.teal, size: 26),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AshrayType.cardTitle),
                      const SizedBox(height: 4),
                      Text(description, style: AshrayType.body2),
                    ],
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_rounded,
                  color: AshrayColors.inkFaint,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
