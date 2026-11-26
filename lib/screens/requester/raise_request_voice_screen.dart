import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../../core/coverage_zones.dart";
import "../../models/enums.dart";
import "../../providers/app_providers.dart";
import "../../services/field_extractor.dart";
import "../../theme/app_colors.dart";
import "../../theme/app_typography.dart";
import "raise_request_confirm_screen.dart";

class RaiseRequestVoiceScreen extends ConsumerStatefulWidget {
  final String requesterId;

  const RaiseRequestVoiceScreen({super.key, required this.requesterId});

  @override
  ConsumerState<RaiseRequestVoiceScreen> createState() =>
      _RaiseRequestVoiceScreenState();
}

class _RaiseRequestVoiceScreenState extends ConsumerState<RaiseRequestVoiceScreen> {
  String _transcript = "";
  bool _listening = false;
  ExtractedRequestFields? _extracted;

  // Manual fallback values for anything the extractor missed.
  SupportType? _manualSupportType;
  CoverageZone? _manualZone;
  DateTime? _manualDate;
  TimeOfDay? _manualTime;

  Future<void> _toggleListening() async {
    final speech = ref.read(speechServiceProvider);
    if (_listening) {
      await speech.stopListening();
      setState(() => _listening = false);
      _runExtraction();
      return;
    }

    setState(() {
      _listening = true;
      _transcript = "";
      _extracted = null;
    });

    await speech.listen(
      onResult: (text, isFinal) {
        setState(() => _transcript = text);
        if (isFinal) {
          setState(() => _listening = false);
          _runExtraction();
        }
      },
    );
  }

  void _runExtraction() {
    if (_transcript.trim().isEmpty) return;
    final fields = FieldExtractor.extract(_transcript);
    setState(() => _extracted = fields);
    final summary = FieldExtractor.confirmationSummary(fields);
    ref.read(speechServiceProvider).speak(summary);
  }

  bool get _readyToReview {
    final e = _extracted;
    if (e == null) return false;
    final supportType = e.supportType ?? _manualSupportType;
    final zone = e.coverageZone ?? _manualZone;
    final hasDateTime = e.datetime != null || (_manualDate != null && _manualTime != null);
    return supportType != null && zone != null && hasDateTime;
  }

  void _continue() {
    final e = _extracted!;
    final supportType = e.supportType ?? _manualSupportType!;
    final zone = e.coverageZone ?? _manualZone!;
    DateTime datetime;
    if (e.datetime != null) {
      datetime = e.datetime!;
    } else {
      datetime = DateTime(
        _manualDate!.year,
        _manualDate!.month,
        _manualDate!.day,
        _manualTime!.hour,
        _manualTime!.minute,
      );
    }

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RaiseRequestConfirmScreen(
          requesterId: widget.requesterId,
          supportType: supportType,
          coverageZone: zone,
          datetime: datetime,
          missingFieldNotes: FieldExtractor.missingFieldPrompts(e),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Speak your request")),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Text(
                _listening
                    ? "Listening..."
                    : (_transcript.isEmpty
                        ? "Tap the mic and tell us what you need"
                        : "Tap the mic to try again"),
                style: AshrayType.body2,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              Semantics(
                button: true,
                label: _listening ? "Stop recording" : "Start recording",
                child: GestureDetector(
                  onTap: _toggleListening,
                  child: Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _listening ? AshrayColors.urgent : AshrayColors.teal,
                    ),
                    child: Icon(
                      _listening ? Icons.stop_rounded : Icons.mic_rounded,
                      color: Colors.white,
                      size: 40,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              if (_transcript.isNotEmpty)
                Semantics(
                  liveRegion: true,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AshrayColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AshrayColors.divider),
                    ),
                    child: Text('"$_transcript"', style: AshrayType.body1),
                  ),
                ),
              if (_extracted != null) ...[
                const SizedBox(height: 20),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    FieldExtractor.confirmationSummary(_extracted!),
                    style: AshrayType.cardTitle,
                  ),
                ),
                for (final prompt in FieldExtractor.missingFieldPrompts(_extracted!))
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      prompt,
                      style: AshrayType.body2.copyWith(color: AshrayColors.marigoldDark),
                    ),
                  ),
                if (_extracted!.supportType == null) ...[
                  const SizedBox(height: 12),
                  _ManualSupportTypePicker(
                    value: _manualSupportType,
                    onChanged: (v) => setState(() => _manualSupportType = v),
                  ),
                ],
                if (_extracted!.coverageZone == null) ...[
                  const SizedBox(height: 12),
                  _ManualZonePicker(
                    value: _manualZone,
                    onChanged: (v) => setState(() => _manualZone = v),
                  ),
                ],
                if (_extracted!.datetime == null) ...[
                  const SizedBox(height: 12),
                  _ManualDateTimePicker(
                    date: _manualDate,
                    time: _manualTime,
                    onDateChanged: (v) => setState(() => _manualDate = v),
                    onTimeChanged: (v) => setState(() => _manualTime = v),
                  ),
                ],
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: _readyToReview ? _continue : null,
                  child: const Text("Continue"),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ManualSupportTypePicker extends StatelessWidget {
  final SupportType? value;
  final ValueChanged<SupportType?> onChanged;

  const _ManualSupportTypePicker({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      children: SupportType.values
          .map(
            (t) => ChoiceChip(
              label: Text(t.displayLabel),
              selected: value == t,
              onSelected: (_) => onChanged(t),
            ),
          )
          .toList(),
    );
  }
}

class _ManualZonePicker extends StatelessWidget {
  final CoverageZone? value;
  final ValueChanged<CoverageZone?> onChanged;

  const _ManualZonePicker({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<CoverageZone>(
      initialValue: value,
      decoration: const InputDecoration(labelText: "Area"),
      items: CoverageZone.values
          .map((z) => DropdownMenuItem(value: z, child: Text(z.displayLabel)))
          .toList(),
      onChanged: onChanged,
    );
  }
}

class _ManualDateTimePicker extends StatelessWidget {
  final DateTime? date;
  final TimeOfDay? time;
  final ValueChanged<DateTime?> onDateChanged;
  final ValueChanged<TimeOfDay?> onTimeChanged;

  const _ManualDateTimePicker({
    required this.date,
    required this.time,
    required this.onDateChanged,
    required this.onTimeChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: DateTime.now().add(const Duration(days: 1)),
                firstDate: DateTime.now(),
                lastDate: DateTime.now().add(const Duration(days: 365)),
              );
              onDateChanged(picked);
            },
            child: Text(date == null ? "Date" : "${date!.month}/${date!.day}"),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton(
            onPressed: () async {
              final picked = await showTimePicker(
                context: context,
                initialTime: const TimeOfDay(hour: 10, minute: 0),
              );
              onTimeChanged(picked);
            },
            child: Text(time == null ? "Time" : time!.format(context)),
          ),
        ),
      ],
    );
  }
}
