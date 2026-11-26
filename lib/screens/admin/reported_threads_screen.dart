import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../../providers/app_providers.dart";
import "../../theme/app_colors.dart";
import "../../theme/app_typography.dart";

/// Institution admin only. It is not one of the super admin's scoped actions,
/// so the super admin dashboard never links to it.
class ReportedThreadsScreen extends ConsumerWidget {
  const ReportedThreadsScreen({super.key});

  Future<void> _review(WidgetRef ref, BuildContext context, String requestId, bool approve) async {
    try {
      await ref.read(firestoreServiceProvider).reviewReportedThread(
            requestId: requestId,
            approve: approve,
          );
      ref.invalidate(reportedThreadsProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Couldn't submit review: $e")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final threadsAsync = ref.watch(reportedThreadsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text("Reported conversations")),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async => ref.invalidate(reportedThreadsProvider),
          child: threadsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text("Couldn't load reports: $e")),
            data: (threads) {
              if (threads.isEmpty) {
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text("Nothing reported right now.", style: AshrayType.body2),
                  ],
                );
              }
              return ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                itemCount: threads.length,
                itemBuilder: (context, index) {
                  final t = threads[index];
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
                        Text(
                          "${t.requesterName} · ${t.providerName}",
                          style: AshrayType.cardTitle,
                        ),
                        const SizedBox(height: 4),
                        Text("Reported by ${t.reportedByName}", style: AshrayType.body2),
                        if (t.reportReason != null && t.reportReason!.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text('"${t.reportReason}"', style: AshrayType.caption),
                        ],
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => _review(ref, context, t.requestId, false),
                                child: const Text("Dismiss"),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ElevatedButton(
                                onPressed: () => _review(ref, context, t.requestId, true),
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
