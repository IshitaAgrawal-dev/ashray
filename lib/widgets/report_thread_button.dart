import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../providers/app_providers.dart";
import "../theme/app_colors.dart";

/// Flag-for-review action. It records the report on the request; the review
/// itself happens on the institution admin's reported-threads screen.
class ReportThreadButton extends ConsumerWidget {
  final String requestId;
  final String reportedByUserId;

  const ReportThreadButton({
    super.key,
    required this.requestId,
    required this.reportedByUserId,
  });

  Future<void> _openDialog(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Report this conversation"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "This flags the conversation for our team to review. "
              "It won't be resolved automatically.",
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: "What happened? (optional)",
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: AshrayColors.urgent),
            child: const Text("Report"),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    await ref.read(firestoreServiceProvider).reportThread(
          requestId: requestId,
          reportedByUserId: reportedByUserId,
          reason: controller.text.trim(),
        );

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Reported. Thank you for flagging this.")),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return IconButton(
      icon: const Icon(Icons.flag_outlined),
      tooltip: "Report this conversation",
      onPressed: () => _openDialog(context, ref),
    );
  }
}
