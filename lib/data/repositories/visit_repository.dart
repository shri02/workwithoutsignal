import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:works_without_signal/data/services/visit_storage_service.dart';
import 'package:works_without_signal/data/services/visit_sync_api.dart';
import 'package:works_without_signal/domain/models/visit.dart';

/// Configuration for automatic retry backoff after a failed sync attempt.
class RetryPolicy {
  const RetryPolicy({
    this.baseDelay = const Duration(seconds: 2),
    this.maxDelay = const Duration(seconds: 30),
    this.maxAutoAttempts = 5,
  });

  final Duration baseDelay;
  final Duration maxDelay;
  final int maxAutoAttempts;

  /// Computes exponential backoff delay for [retryCount] (1-based).
  Duration delayForAttempt(int retryCount) {
    final exponent = max(0, retryCount - 1);
    final multiplier = 1 << min(exponent, 10);
    final rawMs = baseDelay.inMilliseconds * multiplier;
    return Duration(milliseconds: min(rawMs, maxDelay.inMilliseconds));
  }
}

/// Single source of truth for field visits: local-first persistence + sync queue.
class VisitRepository extends ChangeNotifier {
  VisitRepository({
    required this._storageService,
    required this._syncApi,
    this._retryPolicy = const RetryPolicy(),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final VisitStorageService _storageService;
  final VisitSyncApi _syncApi;
  final RetryPolicy _retryPolicy;
  final DateTime Function() _now;

  final List<Visit> _visits = <Visit>[];
  Timer? _autoRetryTimer;
  int _idSequence = 0;

  bool _isInitialized = false;
  bool get isInitialized => _isInitialized;

  bool _isSyncing = false;
  bool get isSyncing => _isSyncing;

  bool _syncQueuedAfterCurrentRun = false;

  /// All persisted visits, newest first.
  List<Visit> get allVisits => List<Visit>.unmodifiable(_visits);

  /// Visits logged on today's local calendar date, newest first.
  List<Visit> get todayVisits {
    final today = _now();
    return List<Visit>.unmodifiable(
      _visits.where((visit) => visit.isOnDay(today)),
    );
  }

  int get pendingCount =>
      todayVisits.where((visit) => visit.needsSync).length;

  int get syncedTodayCount =>
      todayVisits.where((visit) => visit.syncStatus == SyncStatus.synced).length;

  /// Loads persisted visits from disk and recovers any interrupted sync states.
  Future<void> initialize({bool triggerSync = true}) async {
    final loaded = await _storageService.loadVisits();
    var recoveredInterrupted = false;

    final normalized = loaded.map((visit) {
      if (visit.syncStatus == SyncStatus.syncing) {
        recoveredInterrupted = true;
        return visit.copyWith(syncStatus: SyncStatus.pending);
      }
      return visit;
    }).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    _visits
      ..clear()
      ..addAll(normalized);

    if (recoveredInterrupted) {
      await _persist();
    }

    _isInitialized = true;
    notifyListeners();

    if (triggerSync && _visits.any((v) => v.needsSync)) {
      await syncPendingVisits();
    }
  }

  /// Saves a visit locally first, then attempts an immediate background sync.
  Future<Visit> logVisit({
    required String shopName,
    required VisitOutcome outcome,
    String note = '',
    String? photoPath,
    bool autoSync = true,
  }) async {
    final timestamp = _now();
    final visit = Visit(
      id: 'visit_${timestamp.microsecondsSinceEpoch}_${_idSequence++}',
      shopName: shopName.trim(),
      outcome: outcome,
      note: note.trim(),
      photoPath: photoPath,
      createdAt: timestamp,
      syncStatus: SyncStatus.pending,
    );

    _visits.insert(0, visit);
    await _persist();
    notifyListeners();

    if (autoSync) {
      unawaited(syncPendingVisits());
    }

    return visit;
  }

  /// Attempts to sync all pending (and optionally failed) visits sequentially.
  Future<void> syncPendingVisits({bool includeFailed = true}) async {
    if (_isSyncing) {
      _syncQueuedAfterCurrentRun = true;
      return;
    }

    _autoRetryTimer?.cancel();
    _autoRetryTimer = null;

    _isSyncing = true;
    notifyListeners();

    try {
      do {
        _syncQueuedAfterCurrentRun = false;
        final candidates = _visits
            .where(
              (visit) =>
                  visit.syncStatus == SyncStatus.pending ||
                  (includeFailed && visit.syncStatus == SyncStatus.failed),
            )
            .toList()
          // Sync oldest queued items first (FIFO).
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

        for (final visit in candidates) {
          await _syncSingleVisit(visit.id);
        }
      } while (_syncQueuedAfterCurrentRun);
    } finally {
      _isSyncing = false;
      notifyListeners();
      _scheduleAutoRetryIfNeeded();
    }
  }

  /// Manually retries a single visit by [visitId].
  Future<void> retryVisit(String visitId) async {
    final index = _indexOfVisit(visitId);
    if (index == -1) return;

    final visit = _visits[index];
    if (visit.syncStatus == SyncStatus.synced ||
        visit.syncStatus == SyncStatus.syncing) {
      return;
    }

    if (_isSyncing) {
      _visits[index] = visit.copyWith(
        syncStatus: SyncStatus.pending,
        clearLastError: true,
      );
      await _persist();
      notifyListeners();
      _syncQueuedAfterCurrentRun = true;
      return;
    }

    _autoRetryTimer?.cancel();
    _autoRetryTimer = null;
    _isSyncing = true;
    notifyListeners();

    try {
      await _syncSingleVisit(visitId);
    } finally {
      _isSyncing = false;
      notifyListeners();
      _scheduleAutoRetryIfNeeded();
    }
  }

  /// Called when connectivity improves so queued items flush immediately.
  Future<void> onNetworkRestored() async {
    _autoRetryTimer?.cancel();
    _autoRetryTimer = null;
    await syncPendingVisits();
  }

  Future<void> _syncSingleVisit(String visitId) async {
    final startIndex = _indexOfVisit(visitId);
    if (startIndex == -1) return;

    final current = _visits[startIndex];
    if (current.syncStatus == SyncStatus.synced) return;

    _visits[startIndex] = current.copyWith(
      syncStatus: SyncStatus.syncing,
      clearLastError: true,
    );
    await _persist();
    notifyListeners();

    try {
      await _syncApi.uploadVisit(_visits[startIndex]);
      final updatedIndex = _indexOfVisit(visitId);
      if (updatedIndex == -1) return;

      _visits[updatedIndex] = _visits[updatedIndex].copyWith(
        syncStatus: SyncStatus.synced,
        syncedAt: _now(),
        clearLastError: true,
      );
      await _persist();
      notifyListeners();
    } on SyncApiException catch (e) {
      await _markVisitFailed(visitId, e.message);
    } catch (e) {
      await _markVisitFailed(visitId, e.toString());
    }
  }

  Future<void> _markVisitFailed(String visitId, String errorMessage) async {
    final index = _indexOfVisit(visitId);
    if (index == -1) return;

    final current = _visits[index];
    _visits[index] = current.copyWith(
      syncStatus: SyncStatus.failed,
      retryCount: current.retryCount + 1,
      lastError: errorMessage,
    );
    await _persist();
    notifyListeners();
  }

  void _scheduleAutoRetryIfNeeded() {
    final retryable = _visits.where(
      (visit) =>
          visit.syncStatus == SyncStatus.failed &&
          visit.retryCount < _retryPolicy.maxAutoAttempts,
    );
    if (retryable.isEmpty) return;

    final minAttemptCount = retryable
        .map((visit) => visit.retryCount)
        .reduce(min);
    final delay = _retryPolicy.delayForAttempt(minAttemptCount);

    _autoRetryTimer?.cancel();
    _autoRetryTimer = Timer(delay, () {
      unawaited(syncPendingVisits());
    });
  }

  int _indexOfVisit(String id) {
    return _visits.indexWhere((visit) => visit.id == id);
  }

  Future<void> _persist() => _storageService.saveVisits(_visits);

  @override
  void dispose() {
    _autoRetryTimer?.cancel();
    super.dispose();
  }
}
