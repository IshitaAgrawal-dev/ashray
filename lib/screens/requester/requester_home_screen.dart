import "package:flutter/material.dart";
import "package:flutter/semantics.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../../providers/app_providers.dart";
import "../../theme/app_colors.dart";
import "../../theme/app_typography.dart";
import "../../widgets/log_out_button.dart";
import "../../widgets/my_requests_list.dart";
import "raise_request_screen.dart";

/// The requester does not wait for an automatic match. A request sits on the
/// Sarthi board, Sarthis raise their hand, and the requester picks from "See
/// who's willing" on the request's card.
///
/// Visually the call to action comes before the list, since that is what a
/// first-time visitor needs. Screen-reader focus goes to Active Requests first
/// and the call to action second, because a returning candidate checking on a
/// request should not have to move past the button every time. This is done
/// with OrdinalSortKey rather than reordering the widgets, so the visual
/// layout is unchanged.
class RequesterHomeScreen extends ConsumerWidget {
  const RequesterHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userAsync = ref.watch(currentUserProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text("Ashray"),
        actions: const [LogOutButton()],
      ),
      body: userAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text("Something went wrong: $e")),
        data: (user) {
          if (user == null) {
            return const Center(child: Text("Please log in again."));
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    sortKey: const OrdinalSortKey(1),
                    child: _RaiseRequestCta(requesterId: user.id),
                  ),
                  const SizedBox(height: 28),
                  Semantics(
                    sortKey: const OrdinalSortKey(0),
                    container: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("Active requests", style: AshrayType.screenTitle),
                        const SizedBox(height: 12),
                        MyRequestsList(
                          userId: user.id,
                          emptyMessage:
                              "Nothing here yet. Raise a request above when "
                              "you need support.",
                        ),
                      ],
                    ),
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

class _RaiseRequestCta extends StatelessWidget {
  final String requesterId;

  const _RaiseRequestCta({required this.requesterId});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => RaiseRequestScreen(requesterId: requesterId),
          ),
        ),
        icon: const Icon(Icons.mic_rounded, size: 22),
        label: const Padding(
          padding: EdgeInsets.symmetric(vertical: 6),
          child: Text("Raise a Sarthi Request"),
        ),
        style: ElevatedButton.styleFrom(
          minimumSize: const Size.fromHeight(64),
          backgroundColor: AshrayColors.teal,
        ),
      ),
    );
  }
}
