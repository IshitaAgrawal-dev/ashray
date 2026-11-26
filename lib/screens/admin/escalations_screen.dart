import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../../providers/app_providers.dart";
import "../../theme/app_colors.dart";
import "../../theme/app_typography.dart";

/// View only: escalations can be read but not resolved. Used by both
/// institution admins (their own institution's escalations) and the super
/// admin (independent-candidate escalations). getEscalations branches on the
/// server, so this screen just renders whatever comes back.
class EscalationsScreen extends ConsumerWidget {
  final String title;

  const EscalationsScreen({super.key, required this.title});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final escalationsAsync = ref.watch(adminEscalationsProvider);

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async => ref.invalidate(adminEscalationsProvider),
          child: escalationsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text("Couldn't load escalations: $e")),
            data: (escalations) {
              if (escalations.isEmpty) {
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text("Nothing escalated right now.", style: AshrayType.body2),
                  ],
                );
              }
              return ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                itemCount: escalations.length,
                itemBuilder: (context, index) {
                  final e = escalations[index];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AshrayColors.urgentLight,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "${e.requesterName}'s request",
                          style: AshrayType.cardTitle.copyWith(color: AshrayColors.urgent),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          "Cancelled by ${e.cancelledByRole} (was matched with ${e.previousProviderName})",
                          style: AshrayType.body2,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          "Reason: ${e.reason}",
                          style: AshrayType.caption,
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
