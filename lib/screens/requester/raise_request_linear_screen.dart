import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../../core/coverage_zones.dart";
import "../../models/enums.dart";
import "../../providers/app_providers.dart";
import "../../theme/app_colors.dart";
import "../../theme/app_typography.dart";
import "raise_request_confirm_screen.dart";

/// Linear fallback: exactly one question on screen at a time. It is also used
/// as-is by the mobility-impaired accessibility profile (minimal multi-step
/// gestures), so nothing here may assume voice input is available.
class RaiseRequestLinearScreen extends ConsumerStatefulWidget {
  final String requesterId;

  const RaiseRequestLinearScreen({super.key, required this.requesterId});

  @override
  ConsumerState<RaiseRequestLinearScreen> createState() =>
      _RaiseRequestLinearScreenState();
}

class _RaiseRequestLinearScreenState
    extends ConsumerState<RaiseRequestLinearScreen> {
  int _step = 0;
  SupportType? _supportType;
  CoverageZone? _zone;
  DateTime? _date;
  TimeOfDay? _time;
  int? _liveCount;
  bool _loadingCount = false;

  static const _totalSteps = 4;

  Future<void> _loadLiveCount() async {
    if (_supportType == null || _zone == null) return;
    setState(() => _loadingCount = true);
    try {
      // Preview only: Sarthis who offer this kind of support in this area. Time
      // is not chosen yet at this step, so it is not part of the count; how well a
      // request fits each Sarthi's hours is worked out later on the Sarthi board.
      final count = await ref.read(firestoreServiceProvider).countEligibleProviders(
            supportType: _supportType!,
            coverageZone: _zone!,
          );
      if (mounted) setState(() => _liveCount = count);
    } catch (_) {
      if (mounted) setState(() => _liveCount = null);
    } finally {
      if (mounted) setState(() => _loadingCount = false);
    }
  }

  void _next() {
    if (_step < _totalSteps - 1) {
      setState(() => _step++);
    } else {
      _goToConfirmation();
    }
  }

  void _back() {
    if (_step == 0) {
      Navigator.of(context).pop();
    } else {
      setState(() => _step--);
    }
  }

  void _goToConfirmation() {
    final date = _date!;
    final time = _time!;
    final datetime = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RaiseRequestConfirmScreen(
          requesterId: widget.requesterId,
          supportType: _supportType!,
          coverageZone: _zone!,
          datetime: datetime,
          missingFieldNotes: const [],
        ),
      ),
    );
  }

  bool get _canProceed => switch (_step) {
        0 => _supportType != null,
        1 => _zone != null,
        2 => _date != null,
        3 => _time != null,
        _ => false,
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("Step ${_step + 1} of $_totalSteps"),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: _back,
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _buildStep()),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _canProceed ? _next : null,
                child: Text(_step == _totalSteps - 1 ? "Review request" : "Next"),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStep() {
    switch (_step) {
      case 0:
        return _QuestionColumn(
          question: "What kind of support do you need?",
          child: Column(
            children: SupportType.values
                .map(
                  (t) => _ChoiceTile(
                    label: t.displayLabel,
                    selected: _supportType == t,
                    onTap: () => setState(() => _supportType = t),
                  ),
                )
                .toList(),
          ),
        );
      case 1:
        return _QuestionColumn(
          question: "Which area is this for?",
          trailing: _zone != null && _supportType != null
              ? _LiveCountBadge(loading: _loadingCount, count: _liveCount)
              : null,
          child: SingleChildScrollView(
            child: Column(
              children: CoverageZone.values
                  .map(
                    (z) => _ChoiceTile(
                      label: z.displayLabel,
                      selected: _zone == z,
                      onTap: () {
                        setState(() => _zone = z);
                        _loadLiveCount();
                      },
                    ),
                  )
                  .toList(),
            ),
          ),
        );
      case 2:
        return _QuestionColumn(
          question: "What date?",
          child: Center(
            child: ElevatedButton.icon(
              icon: const Icon(Icons.calendar_today_rounded),
              label: Text(
                _date == null
                    ? "Choose a date"
                    : "${_date!.year}-${_date!.month.toString().padLeft(2, '0')}-${_date!.day.toString().padLeft(2, '0')}",
              ),
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: DateTime.now().add(const Duration(days: 1)),
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                );
                if (picked != null) setState(() => _date = picked);
              },
            ),
          ),
        );
      case 3:
        return _QuestionColumn(
          question: "What time?",
          child: Center(
            child: ElevatedButton.icon(
              icon: const Icon(Icons.access_time_rounded),
              label: Text(_time == null ? "Choose a time" : _time!.format(context)),
              onPressed: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: const TimeOfDay(hour: 10, minute: 0),
                );
                if (picked != null) setState(() => _time = picked);
              },
            ),
          ),
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

class _QuestionColumn extends StatelessWidget {
  final String question;
  final Widget child;
  final Widget? trailing;

  const _QuestionColumn({required this.question, required this.child, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(question, style: AshrayType.screenTitle)),
            if (trailing != null) trailing!,
          ],
        ),
        const SizedBox(height: 20),
        Expanded(child: child),
      ],
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ChoiceTile({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: Material(
          color: selected ? AshrayColors.tealLight : AshrayColors.surface,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected ? AshrayColors.teal : AshrayColors.divider,
                  width: selected ? 1.5 : 1,
                ),
              ),
              child: Row(
                children: [
                  Expanded(child: Text(label, style: AshrayType.body1)),
                  if (selected)
                    const Icon(Icons.check_circle_rounded, color: AshrayColors.teal),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LiveCountBadge extends StatelessWidget {
  final bool loading;
  final int? count;

  const _LiveCountBadge({required this.loading, required this.count});

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const SizedBox(
        height: 16,
        width: 16,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    if (count == null) return const SizedBox.shrink();
    final label = count == 1 ? "1 Sarthi in this area" : "$count Sarthis in this area";
    return Semantics(
      liveRegion: true,
      label: label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AshrayColors.sageLight,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: AshrayType.caption.copyWith(
            color: AshrayColors.sage,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
