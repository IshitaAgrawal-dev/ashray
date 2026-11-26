import "package:flutter/material.dart";

import "../../providers/app_providers.dart";
import "admin_dashboard_body.dart";
import "escalations_screen.dart";
import "pending_institution_admins_screen.dart";
import "provider_roster_screen.dart";

/// Reuses the dashboard components of the institution admin, without an
/// institution filter, and is limited to three actions: approve or reject
/// pending institution admin signups, verify independent Sarthis, and view
/// escalations for independent candidates. There is no "Reported
/// conversations" tile because that is outside the super admin's scope.
/// There is no self-service way to become a super admin; seed one directly in
/// Firestore and Firebase Auth for testing (see the README).
class SuperAdminDashboardScreen extends StatelessWidget {
  const SuperAdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AdminDashboardBody(
      title: "Super Admin",
      subtitle: "Fulfillment and unmet demand across every institution.",
      navigationTiles: [
        AdminNavTile(
          icon: Icons.admin_panel_settings_rounded,
          title: "Institution account approvals",
          subtitle: "Approve or reject pending Institution Admin signups",
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const PendingInstitutionAdminsScreen()),
          ),
        ),
        AdminNavTile(
          icon: Icons.verified_user_rounded,
          title: "Independent Sarthis",
          subtitle: "Verify Sarthis with no institution affiliation",
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ProviderRosterScreen(
                title: "Independent Sarthis",
                onVerify: (ref, providerId, tiers) => ref
                    .read(firestoreServiceProvider)
                    .verifyIndependentSarthi(providerId, tiers),
              ),
            ),
          ),
        ),
        AdminNavTile(
          icon: Icons.warning_amber_rounded,
          title: "Escalated cancellations",
          subtitle: "Independent candidates only",
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const EscalationsScreen(title: "Escalations (independent)"),
            ),
          ),
        ),
      ],
    );
  }
}
