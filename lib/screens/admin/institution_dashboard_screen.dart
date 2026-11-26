import "package:flutter/material.dart";

import "../../providers/app_providers.dart";
import "admin_dashboard_body.dart";
import "escalations_screen.dart";
import "institution_requests_screen.dart";
import "provider_roster_screen.dart";
import "reported_threads_screen.dart";

class InstitutionDashboardScreen extends StatelessWidget {
  const InstitutionDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AdminDashboardBody(
      title: "Your dashboard",
      subtitle: "Fulfillment and unmet demand across your institution's requests.",
      navigationTiles: [
        AdminNavTile(
          icon: Icons.volunteer_activism_rounded,
          title: "Your requests",
          subtitle: "Raise a volunteer need and pick from who's willing",
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const InstitutionRequestsScreen()),
          ),
        ),
        AdminNavTile(
          icon: Icons.people_alt_rounded,
          title: "Provider roster",
          subtitle: "Pending verifications shown first",
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ProviderRosterScreen(
                title: "Provider roster",
                onVerify: (ref, providerId, tiers) =>
                    ref.read(firestoreServiceProvider).verifySarthi(providerId, tiers),
              ),
            ),
          ),
        ),
        AdminNavTile(
          icon: Icons.warning_amber_rounded,
          title: "Escalated & at-risk requests",
          subtitle: "Late cancellations that couldn't be silently resolved",
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const EscalationsScreen(title: "Escalations"),
            ),
          ),
        ),
        AdminNavTile(
          icon: Icons.flag_rounded,
          title: "Reported conversations",
          subtitle: "Flagged threads awaiting review",
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const ReportedThreadsScreen()),
          ),
        ),
      ],
    );
  }
}
