import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../../models/admin_dashboard_models.dart";
import "../../providers/app_providers.dart";
import "../../theme/app_colors.dart";
import "../../theme/app_typography.dart";
import "../../widgets/log_out_button.dart";

/// The landing view shared by the institution admin and super admin
/// dashboards: fulfillment rate and unmet demand are shown immediately rather
/// than behind a tab. [navigationTiles] lets each parent screen add its own
/// role-specific actions below the shared body.
class AdminDashboardBody extends ConsumerWidget {
  final String title;
  final String subtitle;
  final List<Widget> navigationTiles;

  const AdminDashboardBody({
    super.key,
    required this.title,
    required this.subtitle,
    required this.navigationTiles,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboardAsync = ref.watch(institutionDashboardProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: const [LogOutButton()],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async => ref.invalidate(institutionDashboardProvider),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(subtitle, style: AshrayType.body2),
                const SizedBox(height: 20),
                dashboardAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (_, __) => _ErrorCard(
                    onRetry: () => ref.invalidate(institutionDashboardProvider),
                  ),
                  data: (summary) => _DashboardStats(summary: summary),
                ),
                const SizedBox(height: 28),
                ...navigationTiles,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashboardStats extends StatelessWidget {
  final DashboardSummary summary;

  const _DashboardStats({required this.summary});

  @override
  Widget build(BuildContext context) {
    final rate = summary.fulfillmentRate;
    final ratePercent = rate == null ? "n/a" : "${(rate * 100).round()}%";

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _StatCard(
                label: "Fulfillment rate",
                value: ratePercent,
                color: AshrayColors.sage,
                background: AshrayColors.sageLight,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _StatCard(
                label: "Unmet demand",
                value: "${summary.unmetCount}",
                color: AshrayColors.urgent,
                background: AshrayColors.urgentLight,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _StatCard(
          label: "Still open, waiting for Sarthis",
          value: "${summary.openCount}",
          color: AshrayColors.marigoldDark,
          background: AshrayColors.amberLight,
        ),
        const SizedBox(height: 6),
        Text(
          "${summary.fulfilledCount} of ${summary.totalRequests} requests "
          "filled"
          "${summary.slotsNeeded > summary.totalRequests ? ' · ${summary.slotsFilled} of ${summary.slotsNeeded} volunteer spots picked' : ''}",
          style: AshrayType.caption,
        ),
        if (summary.unmetRequests.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text("Not filled in time", style: AshrayType.cardTitle),
          const SizedBox(height: 10),
          for (final r in summary.unmetRequests) ...[
            _UnmetTile(entry: r),
            const SizedBox(height: 8),
          ],
        ],
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final Color background;

  const _StatCard({
    required this.label,
    required this.value,
    required this.color,
    required this.background,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: AshrayType.heroTitle.copyWith(color: color, fontSize: 26)),
          const SizedBox(height: 4),
          Text(label, style: AshrayType.caption),
        ],
      ),
    );
  }
}

class _UnmetTile extends StatelessWidget {
  final UnmetRequestSummary entry;

  const _UnmetTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AshrayColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AshrayColors.divider),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("${entry.requesterName} · ${entry.supportType}", style: AshrayType.label),
                Text(
                  entry.slotsRemaining > 1
                      ? "${entry.coverageZone} · ${entry.slotsRemaining} spots unfilled"
                      : entry.coverageZone,
                  style: AshrayType.caption,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  final VoidCallback onRetry;

  const _ErrorCard({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AshrayColors.urgentLight,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Something went wrong loading this. Give it another try.",
            style: AshrayType.body2.copyWith(color: AshrayColors.urgent),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: onRetry,
            style: OutlinedButton.styleFrom(
              foregroundColor: AshrayColors.urgent,
              side: const BorderSide(color: AshrayColors.urgent),
            ),
            child: const Text("Try again"),
          ),
        ],
      ),
    );
  }
}

class AdminNavTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const AdminNavTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AshrayColors.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AshrayColors.divider),
            ),
            child: Row(
              children: [
                Icon(icon, color: AshrayColors.teal),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AshrayType.label),
                      Text(subtitle, style: AshrayType.caption),
                    ],
                  ),
                ),
                const Icon(Icons.arrow_forward_rounded, color: AshrayColors.inkFaint),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
