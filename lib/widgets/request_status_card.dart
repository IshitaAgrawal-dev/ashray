import "package:flutter/material.dart";

import "../core/coverage_zones.dart";
import "../models/enums.dart";
import "../models/sarthi_request_model.dart";
import "../theme/app_colors.dart";
import "../theme/app_typography.dart";
import "guided_path_indicator.dart";
import "status_pill.dart";
import "unmet_state_view.dart";

class RequestStatusCard extends StatelessWidget {
  final SarthiRequest request;

  /// Makes the card tappable through to the thread once a Sarthi is picked.
  /// Null hides that affordance.
  final VoidCallback? onTap;

  /// Shown for an open request with at least one interested Sarthi. Opens the
  /// list of who is willing, where the person picks. Null hides the button.
  final VoidCallback? onReviewInterested;

  /// Withdraws the request (open or confirmed). Null hides the button, for
  /// example while a withdrawal is already in flight.
  final VoidCallback? onCancel;

  /// True between confirming a withdrawal and cancelConfirmedRequest
  /// resolving. Swaps the button for an inline spinner so there is always
  /// feedback.
  final bool isCancelling;

  const RequestStatusCard({
    super.key,
    required this.request,
    this.onTap,
    this.onReviewInterested,
    this.onCancel,
    this.isCancelling = false,
  });

  String get _dateLabel {
    const months = [
      "Jan", "Feb", "Mar", "Apr", "May", "Jun",
      "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
    ];
    final d = request.datetime;
    final hour12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final meridiem = d.hour < 12 ? "AM" : "PM";
    final minuteStr = d.minute.toString().padLeft(2, "0");
    return "${months[d.month - 1]} ${d.day}, $hour12:$minuteStr $meridiem";
  }

  @override
  Widget build(BuildContext context) {
    final card = Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    request.supportType.displayLabel,
                    style: AshrayType.cardTitle,
                  ),
                ),
                StatusPill(status: request.status),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              "$_dateLabel  ·  ${request.coverageZone.displayLabel}",
              style: AshrayType.body2,
            ),
            const SizedBox(height: 14),
            GuidedPathIndicator(
              status: request.status,
              hasInterest: request.interestCount > 0,
            ),
            if (request.isInstitutionRaised) ...[
              const SizedBox(height: 10),
              Text(
                "${request.slotsFilled} of ${request.slotsNeeded} "
                "${request.slotsNeeded == 1 ? 'volunteer' : 'volunteers'} picked",
                style: AshrayType.body2.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
            if (request.status == RequestStatus.open) ...[
              const SizedBox(height: 12),
              Text(
                request.interestCount == 0
                    ? "On the Sarthi board. We'll let you know as soon as "
                        "someone raises their hand."
                    : "${request.interestCount} "
                        "${request.interestCount == 1 ? 'Sarthi is' : 'Sarthis are'} "
                        "willing to help.",
                style: AshrayType.body2,
              ),
              if (onReviewInterested != null && request.interestCount > 0) ...[
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  onPressed: onReviewInterested,
                  icon: const Icon(Icons.groups_rounded, size: 18),
                  label: Text(
                    request.interestCount == 1
                        ? "See who's willing"
                        : "See who's willing (${request.interestCount})",
                  ),
                ),
              ],
            ],
            if (request.status == RequestStatus.unmet) ...[
              const SizedBox(height: 14),
              const UnmetStateView(),
            ],
            if ((request.status == RequestStatus.open ||
                    request.status == RequestStatus.confirmed) &&
                (onCancel != null || isCancelling)) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: isCancelling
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
                        onPressed: onCancel,
                        icon: const Icon(Icons.cancel_outlined, size: 18),
                        label: const Text("Withdraw this request"),
                        style: TextButton.styleFrom(foregroundColor: AshrayColors.urgent),
                      ),
              ),
            ],
          ],
        ),
      ),
    );

    return Semantics(
      container: true,
      label:
          "${request.supportType.displayLabel} request for $_dateLabel at "
          "${request.coverageZone.displayLabel}",
      child: onTap == null
          ? card
          : Material(
              color: Colors.transparent,
              child: InkWell(borderRadius: BorderRadius.circular(20), onTap: onTap, child: card),
            ),
    );
  }
}
