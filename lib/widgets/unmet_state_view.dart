import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:url_launcher/url_launcher.dart";

import "../providers/app_providers.dart";
import "../theme/app_colors.dart";
import "../theme/app_typography.dart";

/// Shown for RequestStatus.unmet: the request's date passed while it was still
/// open, so nobody was picked in time.
///
/// It is self-contained. It reads the signed-in requester's institutionId and
/// resolves the helpline number itself, rather than taking a callback that
/// every call site would have to remember to wire up.
class UnmetStateView extends ConsumerWidget {
  const UnmetStateView({super.key});

  Future<void> _launchDialer(BuildContext context, String number) async {
    final uri = Uri(scheme: "tel", path: number);
    final launched = await launchUrl(uri);
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Couldn't open the dialer for $number")),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userAsync = ref.watch(currentUserPrivateProvider);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AshrayColors.urgentLight,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.person_search_rounded,
                color: AshrayColors.urgent,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  "No Sarthi was confirmed in time",
                  style: AshrayType.cardTitle.copyWith(color: AshrayColors.urgent),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            "The date for this request has passed without a Sarthi being "
            "picked. You can raise a new request for another time.",
            style: AshrayType.body2,
          ),
          const SizedBox(height: 16),
          userAsync.when(
            loading: () => const SizedBox(
              height: 16,
              width: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            error: (_, __) => const SizedBox.shrink(),
            data: (user) {
              final institutionId = user?.institutionId;
              if (institutionId == null) {
                // Independent requester: there is no institution to call. Say so plainly
                // instead of showing a disabled button.
                return Text(
                  "You're not currently linked to an institution, so "
                  "there's no helpline to call from here.",
                  style: AshrayType.body2.copyWith(
                    color: AshrayColors.urgent,
                    fontStyle: FontStyle.italic,
                  ),
                );
              }

              final institutionAsync = ref.watch(institutionByIdProvider(institutionId));
              return institutionAsync.when(
                loading: () => const SizedBox(
                  height: 16,
                  width: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                error: (_, __) => const SizedBox.shrink(),
                data: (institution) {
                  final number = institution?.helplineNumber;
                  if (number == null || number.trim().isEmpty) {
                    return Text(
                      "${institution?.name ?? 'Your institution'} hasn't "
                      "added a helpline number yet. It's still worth "
                      "reaching out to them directly if your exam is close.",
                      style: AshrayType.body2,
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "${institution!.name} helpline: $number",
                        style: AshrayType.body2.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () => _launchDialer(context, number),
                        icon: const Icon(Icons.call_rounded),
                        label: const Text("Call institution helpline"),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AshrayColors.urgent,
                          side: const BorderSide(color: AshrayColors.urgent),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}
