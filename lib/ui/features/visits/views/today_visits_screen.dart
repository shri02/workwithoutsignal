import 'dart:io';

import 'package:flutter/material.dart';
import 'package:works_without_signal/data/services/photo_service.dart';
import 'package:works_without_signal/data/services/visit_sync_api.dart';
import 'package:works_without_signal/domain/models/visit.dart';
import 'package:works_without_signal/ui/core/app_theme.dart';
import 'package:works_without_signal/ui/features/visits/view_models/today_visits_view_model.dart';
import 'package:works_without_signal/ui/features/visits/views/log_visit_screen.dart';

class TodayVisitsScreen extends StatelessWidget {
  const TodayVisitsScreen({
    super.key,
    required this.viewModel,
    required this.photoService,
  });

  final TodayVisitsViewModel viewModel;
  final PhotoService photoService;

  Future<void> _openLogVisit(BuildContext context) async {
    final savedVisit = await Navigator.of(context).push<Visit>(
      MaterialPageRoute(
        builder: (_) => LogVisitScreen(
          viewModel: viewModel,
          photoService: photoService,
        ),
      ),
    );

    if (savedVisit != null && context.mounted) {
      final isOffline = viewModel.networkMode == NetworkSimulationMode.offline;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              isOffline
                  ? 'Saved "${savedVisit.shopName}" offline — queued for sync.'
                  : 'Logged visit for "${savedVisit.shopName}".',
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final visits = viewModel.visits;
        final pendingCount = viewModel.pendingCount;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              "Today's Visits",
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: TextButton.icon(
                  onPressed: viewModel.isSyncing || pendingCount == 0
                      ? null
                      : () => viewModel.syncAll(),
                  icon: viewModel.isSyncing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync, size: 18),
                  label: Text(
                    viewModel.isSyncing
                        ? 'Syncing'
                        : pendingCount > 0
                            ? 'Sync ($pendingCount)'
                            : 'Synced',
                  ),
                ),
              ),
            ],
          ),
          body: !viewModel.isInitialized
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: viewModel.syncAll,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                    children: [
                      _SignalStatusCard(
                        networkMode: viewModel.networkMode,
                        totalCount: visits.length,
                        syncedCount: viewModel.syncedCount,
                        pendingCount: pendingCount,
                        onSelectMode: viewModel.setNetworkMode,
                      ),
                      const SizedBox(height: 16),
                      if (visits.isEmpty)
                        _EmptyVisitsState(
                          onLogPressed: () => _openLogVisit(context),
                        )
                      else
                        ...visits.map(
                          (visit) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _VisitCard(
                              visit: visit,
                              onRetry: () => viewModel.retryVisit(visit.id),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _openLogVisit(context),
            icon: const Icon(Icons.add_business_outlined),
            label: const Text('Log Visit'),
          ),
        );
      },
    );
  }
}

class _SignalStatusCard extends StatelessWidget {
  const _SignalStatusCard({
    required this.networkMode,
    required this.totalCount,
    required this.syncedCount,
    required this.pendingCount,
    required this.onSelectMode,
  });

  final NetworkSimulationMode networkMode;
  final int totalCount;
  final int syncedCount;
  final int pendingCount;
  final ValueChanged<NetworkSimulationMode> onSelectMode;

  @override
  Widget build(BuildContext context) {
    final (Color accent, IconData icon) = switch (networkMode) {
      NetworkSimulationMode.online => (AppTheme.syncedColor, Icons.wifi),
      NetworkSimulationMode.offline => (AppTheme.failedColor, Icons.wifi_off),
      NetworkSimulationMode.flaky => (
          AppTheme.pendingColor,
          Icons.network_check,
        ),
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: accent, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Signal: ${networkMode.label}',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        networkMode.description,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Colors.grey.shade700,
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: NetworkSimulationMode.values.map((mode) {
                final selected = mode == networkMode;
                return ChoiceChip(
                  label: Text(mode.label),
                  selected: selected,
                  onSelected: (_) => onSelectMode(mode),
                  visualDensity: VisualDensity.compact,
                );
              }).toList(),
            ),
            const Divider(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '$totalCount ${totalCount == 1 ? 'visit' : 'visits'} today',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                Text(
                  '$syncedCount synced · $pendingCount waiting',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: pendingCount > 0
                            ? AppTheme.pendingColor
                            : Colors.grey.shade700,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _VisitCard extends StatelessWidget {
  const _VisitCard({
    required this.visit,
    required this.onRetry,
  });

  final Visit visit;
  final VoidCallback onRetry;

  String _formatTime(DateTime dt) {
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final photoPath = visit.photoPath;
    final hasPhotoFile =
        photoPath != null && photoPath.isNotEmpty && File(photoPath).existsSync();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        visit.shopName,
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _OutcomeBadge(outcome: visit.outcome),
                          Text(
                            _formatTime(visit.createdAt),
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _SyncStatusBadge(visit: visit),
              ],
            ),
            if (visit.note.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                visit.note,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Colors.grey.shade800,
                    ),
              ),
            ],
            if (hasPhotoFile) ...[
              const SizedBox(height: 10),
              GestureDetector(
                onTap: () => _showPhotoDialog(context, photoPath),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.file(
                    File(photoPath),
                    height: 110,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ],
            if (visit.syncStatus == SyncStatus.failed) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.failedColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 16,
                      color: AppTheme.failedColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${visit.lastError ?? 'Upload failed'} (attempt ${visit.retryCount})',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppTheme.failedColor,
                            ),
                      ),
                    ),
                    TextButton(
                      onPressed: onRetry,
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: AppTheme.failedColor,
                      ),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showPhotoDialog(BuildContext context, String path) {
    showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.file(File(path), fit: BoxFit.contain),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  }
}

class _OutcomeBadge extends StatelessWidget {
  const _OutcomeBadge({required this.outcome});

  final VisitOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final Color color = switch (outcome) {
      VisitOutcome.orderPlaced => AppTheme.syncedColor,
      VisitOutcome.followUpNeeded => AppTheme.syncingColor,
      VisitOutcome.notInterested => Colors.grey.shade700,
      VisitOutcome.shopClosed => AppTheme.pendingColor,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        outcome.label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

class _SyncStatusBadge extends StatelessWidget {
  const _SyncStatusBadge({required this.visit});

  final Visit visit;

  @override
  Widget build(BuildContext context) {
    final (Color color, IconData icon, String label) = switch (visit.syncStatus) {
      SyncStatus.synced => (
          AppTheme.syncedColor,
          Icons.cloud_done_outlined,
          'Synced',
        ),
      SyncStatus.pending => (
          AppTheme.pendingColor,
          Icons.cloud_queue_outlined,
          'Queued',
        ),
      SyncStatus.syncing => (
          AppTheme.syncingColor,
          Icons.cloud_upload_outlined,
          'Syncing',
        ),
      SyncStatus.failed => (
          AppTheme.failedColor,
          Icons.cloud_off_outlined,
          'Retry #${visit.retryCount}',
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (visit.syncStatus == SyncStatus.syncing)
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: color,
              ),
            )
          else
            Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}

class _EmptyVisitsState extends StatelessWidget {
  const _EmptyVisitsState({required this.onLogPressed});

  final VoidCallback onLogPressed;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
        child: Column(
          children: [
            Icon(
              Icons.storefront_outlined,
              size: 48,
              color: Colors.grey.shade500,
            ),
            const SizedBox(height: 12),
            Text(
              'No visits logged today',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              'Log every shop visit on the road. Records save safely on your phone even without signal and sync when connection returns.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.grey.shade700,
                  ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onLogPressed,
              icon: const Icon(Icons.add),
              label: const Text('Log First Visit'),
            ),
          ],
        ),
      ),
    );
  }
}
