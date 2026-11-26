import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../../core/coverage_zones.dart";
import "../../models/enums.dart";
import "../../providers/app_providers.dart";
import "../../theme/app_colors.dart";
import "../../theme/app_typography.dart";

/// An institution admin raises a need on behalf of the institution: "we need
/// N volunteers on these dates". One request is created per date, so each
/// fills, confirms and expires on its own. Sarthis browse them on the board
/// and raise their hand; the admin then picks, up to N per date.
///
/// Who can see it is the admin's choice: the general Sarthi pool, or only
/// Sarthis affiliated with this institution (for example its own NSS or
/// practical-credit students).
class RaiseInstitutionRequestScreen extends ConsumerStatefulWidget {
  const RaiseInstitutionRequestScreen({super.key});

  @override
  ConsumerState<RaiseInstitutionRequestScreen> createState() =>
      _RaiseInstitutionRequestScreenState();
}

class _RaiseInstitutionRequestScreenState
    extends ConsumerState<RaiseInstitutionRequestScreen> {
  static const _maxDates = 14;
  static const _maxSlots = 50;
  static const _maxNoteLength = 280;

  final _noteCtrl = TextEditingController();
  SupportType? _supportType;
  CoverageZone? _zone;
  int _slots = 2;
  PoolScope _poolScope = PoolScope.institutionOnly;
  final List<DateTime> _datetimes = [];
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  static String _label(DateTime d) {
    const months = [
      "Jan", "Feb", "Mar", "Apr", "May", "Jun",
      "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
    ];
    final hour12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final meridiem = d.hour < 12 ? "AM" : "PM";
    final minuteStr = d.minute.toString().padLeft(2, "0");
    return "${months[d.month - 1]} ${d.day}, $hour12:$minuteStr $meridiem";
  }

  Future<void> _addDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 10, minute: 0),
    );
    if (time == null || !mounted) return;

    final picked = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (!picked.isAfter(DateTime.now())) {
      setState(() => _error = "Please choose a time that hasn't passed yet.");
      return;
    }
    if (_datetimes.contains(picked)) return;

    setState(() {
      _error = null;
      _datetimes.add(picked);
      _datetimes.sort();
    });
  }

  Future<void> _submit() async {
    if (_supportType == null) {
      setState(() => _error = "Choose what kind of support you need.");
      return;
    }
    if (_zone == null) {
      setState(() => _error = "Choose where it's needed.");
      return;
    }
    if (_datetimes.isEmpty) {
      setState(() => _error = "Add at least one date.");
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final note = _noteCtrl.text.trim();
      await ref.read(firestoreServiceProvider).submitInstitutionRequest(
            supportType: _supportType!,
            coverageZone: _zone!,
            datetimes: _datetimes,
            slotsNeeded: _slots,
            poolScope: _poolScope,
            note: note.isEmpty ? null : note,
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => _error = "Couldn't send this: $e");
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Raise a volunteer need")),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("What do you need?", style: AshrayType.screenTitle),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in SupportType.values)
                    ChoiceChip(
                      label: Text(t.shortLabel),
                      selected: _supportType == t,
                      onSelected: (_) => setState(() => _supportType = t),
                      selectedColor: AshrayColors.tealLight,
                    ),
                ],
              ),
              const SizedBox(height: 24),
              Text("Where?", style: AshrayType.screenTitle),
              const SizedBox(height: 10),
              DropdownButtonFormField<CoverageZone>(
                initialValue: _zone,
                isExpanded: true,
                decoration: const InputDecoration(labelText: "Area"),
                items: [
                  for (final z in CoverageZone.values)
                    DropdownMenuItem(value: z, child: Text(z.displayLabel)),
                ],
                onChanged: (z) => setState(() => _zone = z),
              ),
              const SizedBox(height: 24),
              Text("How many volunteers on each date?", style: AshrayType.screenTitle),
              const SizedBox(height: 10),
              Row(
                children: [
                  IconButton.outlined(
                    tooltip: "Fewer volunteers",
                    onPressed: _slots > 1 ? () => setState(() => _slots--) : null,
                    icon: const Icon(Icons.remove_rounded),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Semantics(
                      liveRegion: true,
                      label: "$_slots volunteers",
                      child: Text("$_slots", style: AshrayType.heroTitle),
                    ),
                  ),
                  IconButton.outlined(
                    tooltip: "More volunteers",
                    onPressed: _slots < _maxSlots ? () => setState(() => _slots++) : null,
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Text("On which dates?", style: AshrayType.screenTitle),
              const SizedBox(height: 6),
              Text(
                "Each date is filled separately.",
                style: AshrayType.body2,
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < _datetimes.length; i++)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_rounded, color: AshrayColors.teal),
                  title: Text(_label(_datetimes[i])),
                  trailing: IconButton(
                    tooltip: "Remove ${_label(_datetimes[i])}",
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () => setState(() => _datetimes.removeAt(i)),
                  ),
                ),
              OutlinedButton.icon(
                onPressed: _datetimes.length >= _maxDates ? null : _addDate,
                icon: const Icon(Icons.add_rounded),
                label: Text(_datetimes.isEmpty ? "Add a date" : "Add another date"),
              ),
              const SizedBox(height: 24),
              Text("Who can respond?", style: AshrayType.screenTitle),
              const SizedBox(height: 10),
              RadioListTile<PoolScope>(
                contentPadding: EdgeInsets.zero,
                value: PoolScope.institutionOnly,
                groupValue: _poolScope,
                onChanged: (v) => setState(() => _poolScope = v ?? _poolScope),
                title: const Text("Only our own Sarthis"),
                subtitle: const Text(
                  "Sarthis affiliated with your institution, such as your "
                  "NSS or practical-credit students.",
                ),
              ),
              RadioListTile<PoolScope>(
                contentPadding: EdgeInsets.zero,
                value: PoolScope.open,
                groupValue: _poolScope,
                onChanged: (v) => setState(() => _poolScope = v ?? _poolScope),
                title: const Text("Any Sarthi"),
                subtitle: const Text("Also open to the general Sarthi pool."),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _noteCtrl,
                maxLines: 3,
                maxLength: _maxNoteLength,
                decoration: const InputDecoration(
                  labelText: "A note for Sarthis (optional)",
                  hintText: "For example: semester exams, Block C, arrive 30 minutes early.",
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: AshrayType.body2.copyWith(color: AshrayColors.urgent)),
              ],
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _submitting ? null : _submit,
                  child: _submitting
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(
                          _datetimes.length > 1
                              ? "Post ${_datetimes.length} requests"
                              : "Post request",
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
