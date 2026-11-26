import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../../providers/app_providers.dart";
import "../../theme/app_typography.dart";
import "../../widgets/my_requests_list.dart";
import "raise_institution_request_screen.dart";

/// The requests an institution admin has raised: how many volunteers are
/// picked for each, who is willing, and the thread with the picked group.
/// It offers the same list and actions a requester gets (see MyRequestsList);
/// an institution request is just a request with more than one spot.
class InstitutionRequestsScreen extends ConsumerWidget {
  const InstitutionRequestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userAsync = ref.watch(currentUserProvider);

    return Scaffold(
      appBar: AppBar(title: const Text("Your requests")),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const RaiseInstitutionRequestScreen()),
        ),
        icon: const Icon(Icons.add_rounded),
        label: const Text("Raise a need"),
      ),
      body: userAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text("Something went wrong: $e")),
        data: (user) {
          if (user == null) return const Center(child: Text("Please log in again."));
          return SafeArea(
            child: SingleChildScrollView(
              // Room for the floating button so it never covers the last card.
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Volunteer needs you've raised",
                    style: AshrayType.screenTitle,
                  ),
                  const SizedBox(height: 12),
                  MyRequestsList(
                    userId: user.id,
                    emptyMessage:
                        "Nothing raised yet. Use \"Raise a need\" to ask for "
                        "volunteers on one or more dates.",
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
