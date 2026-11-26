import "package:flutter/material.dart";

import "../models/enums.dart";
import "../theme/app_colors.dart";

/// Dotted trail from a start marker to a destination marker, used on request
/// status cards so progress reads as a journey rather than a bar. The walked
/// part is solid teal with a marigold dot at the current position. The three
/// markers are: request raised, a Sarthi has raised their hand, a Sarthi is
/// picked.
///
/// The steps are a real sequence, so a linear step marker is appropriate here.
class GuidedPathIndicator extends StatelessWidget {
  final RequestStatus status;

  /// At least one Sarthi has expressed interest. Only matters while the request
  /// is open: it moves the lit marker from "raised" to "someone is interested".
  final bool hasInterest;

  const GuidedPathIndicator({
    super.key,
    required this.status,
    this.hasInterest = false,
  });

  int get _stepIndex => switch (status) {
        RequestStatus.open => hasInterest ? 1 : 0,
        RequestStatus.confirmed => 2,
        RequestStatus.completed => 2,
        RequestStatus.unmet => 0,
        RequestStatus.cancelled => 0,
      };

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: "Progress: step ${_stepIndex + 1} of 3",
      child: SizedBox(
        height: 28,
        child: CustomPaint(
          painter: _GuidedPathPainter(stepIndex: _stepIndex),
          size: const Size(double.infinity, 28),
        ),
      ),
    );
  }
}

class _GuidedPathPainter extends CustomPainter {
  final int stepIndex; // 0, 1, or 2 of 3 markers

  _GuidedPathPainter({required this.stepIndex});

  @override
  void paint(Canvas canvas, Size size) {
    const markerCount = 3;
    final y = size.height / 2;
    final spacing = size.width / (markerCount - 1);

    final walkedPaint = Paint()
      ..color = AshrayColors.teal
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    final aheadPaint = Paint()
      ..color = AshrayColors.divider
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    // Dotted "ahead" trail across the full width first.
    _drawDottedLine(canvas, Offset(0, y), Offset(size.width, y), aheadPaint);

    // Solid "walked" trail up to the current step.
    if (stepIndex > 0) {
      canvas.drawLine(
        Offset(0, y),
        Offset(spacing * stepIndex, y),
        walkedPaint,
      );
    }

    for (var i = 0; i < markerCount; i++) {
      final cx = spacing * i;
      final isWalked = i <= stepIndex;
      final isCurrent = i == stepIndex;

      canvas.drawCircle(
        Offset(cx, y),
        isCurrent ? 7 : 5,
        Paint()
          ..color = isWalked ? AshrayColors.teal : AshrayColors.divider,
      );

      if (isCurrent) {
        canvas.drawCircle(
          Offset(cx, y),
          3,
          Paint()..color = AshrayColors.marigold,
        );
      }
    }
  }

  void _drawDottedLine(Canvas canvas, Offset start, Offset end, Paint paint) {
    const dashWidth = 4.0;
    const dashSpace = 5.0;
    final totalLength = (end - start).distance;
    final direction = (end - start) / totalLength;
    var covered = 0.0;
    while (covered < totalLength) {
      final segStart = start + direction * covered;
      final segEnd = start + direction * (covered + dashWidth).clamp(0, totalLength);
      canvas.drawLine(segStart, segEnd, paint);
      covered += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(covariant _GuidedPathPainter oldDelegate) =>
      oldDelegate.stepIndex != stepIndex;
}
