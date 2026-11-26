import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../providers/app_providers.dart";
import "../theme/app_typography.dart";

/// Optional institution affiliation. Defaults to "not affiliated" and
/// institutionId stays null. The link is stored on the user so escalation
/// routing has something to read.
class InstitutionPicker extends ConsumerWidget {
  final String? value;
  final ValueChanged<String?> onChanged;

  const InstitutionPicker({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final institutionsAsync = ref.watch(institutionsListProvider);

    return institutionsAsync.when(
      loading: () => const SizedBox(
        height: 52,
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      ),
      error: (_, __) => const SizedBox.shrink(),
      data: (institutions) {
        if (institutions.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Affiliated with an institution?", style: AshrayType.label),
            const SizedBox(height: 4),
            Text(
              "Optional. This just helps route things to the right place "
              "later. Skip it if you're not sure.",
              style: AshrayType.caption,
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String?>(
              initialValue: value,
              decoration: const InputDecoration(labelText: "Institution"),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text("I'm not affiliated with one"),
                ),
                for (final inst in institutions)
                  DropdownMenuItem<String?>(value: inst.id, child: Text(inst.name)),
              ],
              onChanged: onChanged,
            ),
          ],
        );
      },
    );
  }
}
