import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../../providers/app_providers.dart";
import "../../theme/app_colors.dart";
import "../../theme/app_typography.dart";

/// Super admin only. Approving here lifts the pending_verification block and
/// creates the real /institutions/{id} document (see
/// respondToInstitutionAdminSignup).
class PendingInstitutionAdminsScreen extends ConsumerWidget {
  const PendingInstitutionAdminsScreen({super.key});

  Future<void> _respond(
    WidgetRef ref,
    BuildContext context,
    String targetUid,
    bool approve,
  ) async {
    try {
      await ref.read(firestoreServiceProvider).respondToInstitutionAdminSignup(
            targetUid: targetUid,
            approve: approve,
          );
      ref.invalidate(pendingInstitutionAdminsProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Couldn't submit: $e")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pendingAsync = ref.watch(pendingInstitutionAdminsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text("Institution account approvals")),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async => ref.invalidate(pendingInstitutionAdminsProvider),
          child: pendingAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text("Couldn't load pending accounts: $e")),
            data: (pending) {
              if (pending.isEmpty) {
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text("Nothing waiting on you right now.", style: AshrayType.body2),
                  ],
                );
              }
              return ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                itemCount: pending.length,
                itemBuilder: (context, index) {
                  final p = pending[index];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AshrayColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AshrayColors.divider),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.pendingInstitutionName, style: AshrayType.cardTitle),
                        const SizedBox(height: 4),
                        Text("Requested by ${p.displayName}", style: AshrayType.body2),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => _respond(ref, context, p.uid, false),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AshrayColors.urgent,
                                  side: const BorderSide(color: AshrayColors.urgent),
                                ),
                                child: const Text("Reject"),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ElevatedButton(
                                onPressed: () => _respond(ref, context, p.uid, true),
                                child: const Text("Approve"),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}
