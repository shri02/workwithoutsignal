import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:works_without_signal/data/repositories/visit_repository.dart';
import 'package:works_without_signal/data/services/visit_sync_api.dart';
import 'package:works_without_signal/domain/models/visit.dart';

/// Presentation state and actions for Today's Visits and Log Visit screens.
class TodayVisitsViewModel extends ChangeNotifier {
  TodayVisitsViewModel({
    required this._repository,
    required this._syncApi,
  }) {
    _repository.addListener(_onDependencyChanged);
    _syncApi.addListener(_onDependencyChanged);
  }

  final VisitRepository _repository;
  final StubVisitSyncApi _syncApi;

  bool get isInitialized => _repository.isInitialized;
  bool get isSyncing => _repository.isSyncing;
  List<Visit> get visits => _repository.todayVisits;
  int get pendingCount => _repository.pendingCount;
  int get syncedCount => _repository.syncedTodayCount;
  NetworkSimulationMode get networkMode => _syncApi.mode;

  void _onDependencyChanged() {
    notifyListeners();
  }

  void setNetworkMode(NetworkSimulationMode mode) {
    final previousMode = _syncApi.mode;
    if (mode == previousMode) return;
    _syncApi.setMode(mode);
    if (mode != NetworkSimulationMode.offline) {
      unawaited(_repository.onNetworkRestored());
    }
  }

  Future<void> syncAll() => _repository.syncPendingVisits();

  Future<void> retryVisit(String visitId) => _repository.retryVisit(visitId);

  Future<Visit> logVisit({
    required String shopName,
    required VisitOutcome outcome,
    String note = '',
    String? photoPath,
  }) {
    return _repository.logVisit(
      shopName: shopName,
      outcome: outcome,
      note: note,
      photoPath: photoPath,
    );
  }

  @override
  void dispose() {
    _repository.removeListener(_onDependencyChanged);
    _syncApi.removeListener(_onDependencyChanged);
    super.dispose();
  }
}
