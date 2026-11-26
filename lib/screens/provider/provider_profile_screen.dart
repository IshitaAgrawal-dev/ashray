import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../../core/availability_window.dart";
import "../../core/coverage_zones.dart";
import "../../models/enums.dart";
import "../../models/provider_model.dart";
import "../../providers/app_providers.dart";
import "../../theme/app_colors.dart";
import "../../theme/app_typography.dart";
import "../../widgets/skill_tier_chips.dart";

/// A Sarthi's own profile: what they can help with (grouped by skill tier),
/// where, when, and a short intro. The Sarthi board uses it to decide what
/// counts as a good fit, so it has to be editable here, including
/// availability.
///
/// Verification is not editable here. An admin verifies a tier, and adding a
/// new kind of support later shows up as an unverified tier until they do.
class ProviderProfileScreen extends ConsumerStatefulWidget {
  final SarthiProvider provider;

  const ProviderProfileScreen({super.key, required this.provider});

  @override
  ConsumerState<ProviderProfileScreen> createState() => _ProviderProfileScreenState();
}

class _ProviderProfileScreenState extends ConsumerState<ProviderProfileScreen> {
  late final TextEditingController _bioCtrl;
  late Set<SupportType> _supportTypes;
  late Set<CoverageZone> _zones;
  late List<AvailabilityWindow> _windows;
  bool _saving = false;
  String? _error;

  static const _weekdayNames = [
    "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday",
  ];

  @override
  void initState() {
    super.initState();
    _bioCtrl = TextEditingController(text: widget.provider.bio);
    _supportTypes = widget.provider.supportTypes.toSet();
    _zones = widget.provider.coverageZones.toSet();
    _windows = List.of(widget.provider.availabilityWindows);
  }

  @override
  void dispose() {
    _bioCtrl.dispose();
    super.dispose();
  }

  static String _minuteLabel(int minute) {
    final hour = minute ~/ 60;
    final min = minute % 60;
    final hour12 = hour % 12 == 0 ? 12 : hour % 12;
    final meridiem = hour < 12 ? "AM" : "PM";
    return "$hour12:${min.toString().padLeft(2, "0")} $meridiem";
  }

  Future<void> _addWindow() async {
    var weekday = DateTime.monday;
    var start = const TimeOfDay(hour: 9, minute: 0);
    var end = const TimeOfDay(hour: 17, minute: 0);

    final added = await showDialog<AvailabilityWindow>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          Future<void> pickTime(bool isStart) async {
            final picked = await showTimePicker(
              context: context,
              initialTime: isStart ? start : end,
            );
            if (picked == null) return;
            setDialogState(() {
              if (isStart) {
                start = picked;
              } else {
                end = picked;
              }
            });
          }

          final startMinute = start.hour * 60 + start.minute;
          final endMinute = end.hour * 60 + end.minute;
          final valid = endMinute > startMinute;

          return AlertDialog(
            title: const Text("Add a time you're free"),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButton<int>(
                  value: weekday,
                  isExpanded: true,
                  items: [
                    for (var i = 0; i < 7; i++)
                      DropdownMenuItem(value: i + 1, child: Text(_weekdayNames[i])),
                  ],
                  onChanged: (v) => setDialogState(() => weekday = v ?? weekday),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => pickTime(true),
                        child: Text("From ${start.format(context)}"),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => pickTime(false),
                        child: Text("To ${end.format(context)}"),
                      ),
                    ),
                  ],
                ),
                if (!valid) ...[
                  const SizedBox(height: 8),
                  Text(
                    "The end time needs to be after the start time.",
                    style: AshrayType.caption.copyWith(color: AshrayColors.urgent),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text("Cancel"),
              ),
              TextButton(
                onPressed: valid
                    ? () => Navigator.of(dialogContext).pop(
                          AvailabilityWindow(
                            weekday: weekday,
                            startMinute: startMinute,
                            endMinute: endMinute,
                          ),
                        )
                    : null,
                child: const Text("Add"),
              ),
            ],
          );
        },
      ),
    );

    if (added != null && !_windows.contains(added)) {
      setState(() {
        _windows.add(added);
        _windows.sort((a, b) {
          final byDay = a.weekday.compareTo(b.weekday);
          return byDay != 0 ? byDay : a.startMinute.compareTo(b.startMinute);
        });
      });
    }
  }

  Future<void> _save() async {
    if (_supportTypes.isEmpty) {
      setState(() => _error = "Pick at least one kind of support you can offer.");
      return;
    }
    if (_zones.isEmpty) {
      setState(() => _error = "Pick at least one area you can cover.");
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(firestoreServiceProvider).updateProviderProfile(
            providerId: widget.provider.id,
            supportTypes: _supportTypes.toList(),
            coverageZones: _zones.toList(),
            availabilityWindows: _windows,
            bio: _bioCtrl.text.trim(),
          );
      if (!mounted) return;
      ref.invalidate(openRequestsProvider);
      Navigator.of(context).pop();
    } catch (e) {
      setState(() => _error = "Couldn't save: $e");
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final verified = widget.provider.verifiedSkillTiers;

    return Scaffold(
      appBar: AppBar(title: const Text("Your profile")),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("What you can help with", style: AshrayType.screenTitle),
              const SizedBox(height: 6),
              Text(
                "Requests that match this are highlighted for you. A tick "
                "means an admin has verified you for that skill.",
                style: AshrayType.body2,
              ),
              const SizedBox(height: 16),
              for (final tier in SkillTier.values) ...[
                Row(
                  children: [
                    Text(tier.displayLabel, style: AshrayType.cardTitle),
                    const SizedBox(width: 8),
                    if (verified.contains(tier))
                      SkillTierChips(tiers: [tier], verified: [tier]),
                  ],
                ),
                const SizedBox(height: 2),
                Text(tier.description, style: AshrayType.caption),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in SupportType.values.where((t) => t.requiredTier == tier))
                      FilterChip(
                        label: Text(t.shortLabel),
                        selected: _supportTypes.contains(t),
                        onSelected: (v) => setState(
                          () => v ? _supportTypes.add(t) : _supportTypes.remove(t),
                        ),
                        selectedColor: AshrayColors.tealLight,
                        checkmarkColor: AshrayColors.teal,
                      ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
              Text("Other", style: AshrayType.cardTitle),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final t in SupportType.values.where((t) => t.requiredTier == null))
                    FilterChip(
                      label: Text(t.shortLabel),
                      selected: _supportTypes.contains(t),
                      onSelected: (v) => setState(
                        () => v ? _supportTypes.add(t) : _supportTypes.remove(t),
                      ),
                      selectedColor: AshrayColors.tealLight,
                      checkmarkColor: AshrayColors.teal,
                    ),
                ],
              ),
              const SizedBox(height: 28),
              Text("Where you can go", style: AshrayType.screenTitle),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final z in CoverageZone.values)
                    FilterChip(
                      label: Text(z.displayLabel),
                      selected: _zones.contains(z),
                      onSelected: (v) => setState(
                        () => v ? _zones.add(z) : _zones.remove(z),
                      ),
                      selectedColor: AshrayColors.tealLight,
                      checkmarkColor: AshrayColors.teal,
                    ),
                ],
              ),
              const SizedBox(height: 28),
              Text("When you're free", style: AshrayType.screenTitle),
              const SizedBox(height: 6),
              Text(
                _windows.isEmpty
                    ? "You haven't listed any times yet. Until you do, we "
                        "won't rule requests out on timing."
                    : "Requests outside these times show as \"might fit\" "
                        "instead of \"good fit\".",
                style: AshrayType.body2,
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < _windows.length; i++)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_weekdayNames[_windows[i].weekday - 1]),
                  subtitle: Text(
                    "${_minuteLabel(_windows[i].startMinute)} to "
                    "${_minuteLabel(_windows[i].endMinute)}",
                  ),
                  trailing: IconButton(
                    tooltip: "Remove ${_weekdayNames[_windows[i].weekday - 1]} "
                        "${_minuteLabel(_windows[i].startMinute)}",
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () => setState(() => _windows.removeAt(i)),
                  ),
                ),
              OutlinedButton.icon(
                onPressed: _addWindow,
                icon: const Icon(Icons.add_rounded),
                label: const Text("Add a time"),
              ),
              const SizedBox(height: 28),
              Text("A short intro", style: AshrayType.screenTitle),
              const SizedBox(height: 10),
              TextField(
                controller: _bioCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: "Shown to whoever is choosing. A line or two is plenty.",
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(_error!, style: AshrayType.body2.copyWith(color: AshrayColors.urgent)),
              ],
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text("Save profile"),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
