import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../../core/coverage_zones.dart";
import "../../models/enums.dart";
import "../../providers/app_providers.dart";
import "../../theme/app_colors.dart";
import "../../theme/app_typography.dart";
import "requester_home_screen.dart";

/// Every extracted or chosen field gets a spoken and visual confirmation before
/// submission. [missingFieldNotes] carries anything the voice extractor could
/// not confidently fill in so this screen can surface it instead of silently
/// proceeding. In the linear flow it is always empty, since every field was an
/// explicit choice.
class RaiseRequestConfirmScreen extends ConsumerStatefulWidget {
  final String requesterId;
  final SupportType supportType;
  final CoverageZone coverageZone;
  final DateTime datetime;
  final List<String> missingFieldNotes;

  const RaiseRequestConfirmScreen({
    super.key,
    required this.requesterId,
    required this.supportType,
    required this.coverageZone,
    required this.datetime,
    required this.missingFieldNotes,
  });

  @override
  ConsumerState<RaiseRequestConfirmScreen> createState() =>
      _RaiseRequestConfirmScreenState();
}

class _RaiseRequestConfirmScreenState
    extends ConsumerState<RaiseRequestConfirmScreen> {
  bool _submitting = false;
  String? _error;

  String get _dateTimeLabel {
    const months = [
      "January", "February", "March", "April", "May", "June",
      "July", "August", "September", "October", "November", "December",
    ];
    final d = widget.datetime;
    final hour12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final meridiem = d.hour < 12 ? "AM" : "PM";
    final minuteStr = d.minute.toString().padLeft(2, "0");
    return "${months[d.month - 1]} ${d.day}, $hour12:$minuteStr $meridiem";
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref.read(firestoreServiceProvider).submitSarthiRequest(
            requesterId: widget.requesterId,
            supportType: widget.supportType,
            coverageZone: widget.coverageZone,
            datetime: widget.datetime,
          );
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const RequesterHomeScreen()),
        (route) => false,
      );
    } catch (e) {
      setState(() => _error = "Couldn't send your request: $e");
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Review your request")),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.missingFieldNotes.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AshrayColors.amberLight,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: widget.missingFieldNotes
                        .map(
                          (note) => Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              note,
                              style: AshrayType.body2.copyWith(
                                color: AshrayColors.marigoldDark,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Semantics(
                liveRegion: true,
                child: Text(
                  "You said: ${widget.supportType.displayLabel.toLowerCase()}, "
                  "$_dateTimeLabel, ${widget.coverageZone.displayLabel}. "
                  "Is this correct?",
                  style: AshrayType.screenTitle,
                ),
              ),
              const SizedBox(height: 24),
              _SummaryRow(label: "Support", value: widget.supportType.displayLabel),
              _SummaryRow(label: "When", value: _dateTimeLabel),
              _SummaryRow(label: "Where", value: widget.coverageZone.displayLabel),
              const Spacer(),
              if (_error != null) ...[
                Text(_error!, style: AshrayType.body2.copyWith(color: AshrayColors.urgent)),
                const SizedBox(height: 12),
              ],
              OutlinedButton(
                onPressed: _submitting ? null : () => Navigator.of(context).pop(),
                child: const Text("That's not right, let me fix it"),
              ),
              const SizedBox(height: 10),
              ElevatedButton(
                onPressed: _submitting ? null : _submit,
                child: _submitting
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text("Yes, send my request"),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;

  const _SummaryRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(label, style: AshrayType.caption),
          ),
          Expanded(child: Text(value, style: AshrayType.body1)),
        ],
      ),
    );
  }
}
