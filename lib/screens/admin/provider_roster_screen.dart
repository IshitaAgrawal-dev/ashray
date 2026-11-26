import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../../models/admin_dashboard_models.dart";
import "../../models/enums.dart";
import "../../providers/app_providers.dart";
import "../../theme/app_colors.dart";
import "../../theme/app_typography.dart";
import "../../widgets/skill_tier_chips.dart";
import "../../widgets/verification_badge.dart";

/// Used by both institution admins (their own institution's Sarthis) and the
/// super admin (independent Sarthis). getProviderRoster branches on the caller's
/// role on the server, so the screen does not need to know which admin is
/// looking at it. [onVerify] is the one thing that differs (verifySarthi versus
/// verifyIndependentSarthi), so the parent screen injects it. Verification is
/// per skill tier: the admin chooses which of the Sarthi's offered tiers to
/// vouch for and those are passed to [onVerify].
class ProviderRosterScreen extends ConsumerWidget {
  final String title;
  final Future<void> Function(WidgetRef ref, String providerId, List<SkillTier> tiers)
      onVerify;

  const ProviderRosterScreen({super.key, required this.title, required this.onVerify});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rosterAsync = ref.watch(providerRosterProvider);

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async => ref.invalidate(providerRosterProvider),
          child: rosterAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text("Couldn't load the roster: $e")),
            data: (roster) {
              if (roster.isEmpty) {
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text("No Sarthis here yet.", style: AshrayType.body2),
                  ],
                );
              }

              final pending = roster.where((r) => r.isPending).toList();
              final active = roster.where((r) => !r.isPending).toList();

              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                children: [
                  if (pending.isNotEmpty) ...[
                    Text("Pending verification", style: AshrayType.screenTitle),
                    const SizedBox(height: 10),
                    for (final p in pending) ...[
                      _RosterTile(entry: p, onVerify: onVerify),
                      const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 20),
                  ],
                  if (active.isNotEmpty) ...[
                    Text("Roster", style: AshrayType.screenTitle),
                    const SizedBox(height: 10),
                    for (final p in active) ...[
                      _RosterTile(entry: p, onVerify: onVerify),
                      const SizedBox(height: 10),
                    ],
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _RosterTile extends ConsumerStatefulWidget {
  final RosterEntry entry;
  final Future<void> Function(WidgetRef ref, String providerId, List<SkillTier> tiers)
      onVerify;

  const _RosterTile({required this.entry, required this.onVerify});

  @override
  ConsumerState<_RosterTile> createState() => _RosterTileState();
}

class _RosterTileState extends ConsumerState<_RosterTile> {
  bool _verifying = false;

  /// Asks which of the Sarthi's unverified tiers to vouch for. Returns null if
  /// the admin backs out. A Sarthi with no tiered skill (equipment only) has
  /// nothing to choose, so no dialog is shown.
  Future<List<SkillTier>?> _chooseTiers() async {
    final pending = widget.entry.pendingTiers.map(SkillTierFirestore.fromWire).toList();
    if (pending.isEmpty) return const [];

    final chosen = pending.toSet();
    return showDialog<List<SkillTier>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text("Verify ${widget.entry.displayName}"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Choose the skills you're vouching for. You can verify the "
                "others later.",
                style: AshrayType.body2,
              ),
              const SizedBox(height: 8),
              for (final tier in pending)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: chosen.contains(tier),
                  onChanged: (v) => setDialogState(
                    () => v == true ? chosen.add(tier) : chosen.remove(tier),
                  ),
                  title: Text(tier.displayLabel),
                  subtitle: Text(tier.description),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text("Cancel"),
            ),
            TextButton(
              onPressed: chosen.isEmpty
                  ? null
                  : () => Navigator.of(dialogContext).pop(chosen.toList()),
              child: const Text("Verify"),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _verify() async {
    final tiers = await _chooseTiers();
    if (tiers == null || !mounted) return;

    setState(() => _verifying = true);
    try {
      await widget.onVerify(ref, widget.entry.providerId, tiers);
      ref.invalidate(providerRosterProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Couldn't verify: $e")),
        );
      }
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AshrayColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AshrayColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(entry.displayName, style: AshrayType.cardTitle)),
              VerificationBadge(
                tier: VerificationTierFirestore.fromWire(entry.verificationTier),
                institutionName: null,
              ),
            ],
          ),
          if (entry.bio.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(entry.bio, style: AshrayType.body2),
          ],
          const SizedBox(height: 8),
          SkillTierChips(
            tiers: entry.skillTiers.map(SkillTierFirestore.fromWire).toList(),
            verified: entry.verifiedSkillTiers.map(SkillTierFirestore.fromWire).toList(),
          ),
          const SizedBox(height: 6),
          Text(
            entry.supportTypes
                .map((t) => SupportTypeFirestore.fromWire(t).shortLabel)
                .join(", "),
            style: AshrayType.caption,
          ),
          if (entry.isPending) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _verifying ? null : _verify,
                child: _verifying
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(
                        entry.verificationTier == "unverified"
                            ? "Verify"
                            : "Verify new skills",
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
