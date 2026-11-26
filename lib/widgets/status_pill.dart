import "package:flutter/material.dart";

import "../models/enums.dart";
import "../theme/app_colors.dart";
import "../theme/app_typography.dart";

class StatusPillData {
  final String label;
  final Color background;
  final Color foreground;

  const StatusPillData({
    required this.label,
    required this.background,
    required this.foreground,
  });

  factory StatusPillData.forStatus(RequestStatus status) => switch (status) {
        RequestStatus.open => const StatusPillData(
            label: "Waiting for Sarthis",
            background: AshrayColors.amberLight,
            foreground: AshrayColors.marigoldDark,
          ),
        RequestStatus.confirmed => const StatusPillData(
            label: "Sarthi confirmed",
            background: AshrayColors.sageLight,
            foreground: AshrayColors.sage,
          ),
        RequestStatus.unmet => const StatusPillData(
            label: "Not filled in time",
            background: AshrayColors.urgentLight,
            foreground: AshrayColors.urgent,
          ),
        RequestStatus.cancelled => const StatusPillData(
            label: "Withdrawn",
            background: AshrayColors.paperDim,
            foreground: AshrayColors.inkSoft,
          ),
        RequestStatus.completed => const StatusPillData(
            label: "Completed",
            background: AshrayColors.tealLight,
            foreground: AshrayColors.tealDark,
          ),
      };
}

class StatusPill extends StatelessWidget {
  final RequestStatus status;

  const StatusPill({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final data = StatusPillData.forStatus(status);
    return Semantics(
      label: "Status: ${data.label}",
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: data.background,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          data.label,
          style: AshrayType.caption.copyWith(
            color: data.foreground,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
