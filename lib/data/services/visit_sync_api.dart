import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:works_without_signal/domain/models/visit.dart';

/// Simulated network states for demonstrating offline resilience in the app.
enum NetworkSimulationMode {
  online('Online', 'Good signal — visits sync immediately'),
  offline('No Signal', 'Offline — visits are saved locally'),
  flaky('Flaky Signal', 'Intermittent drops — auto-retry kicks in');

  const NetworkSimulationMode(this.label, this.description);

  final String label;
  final String description;
}

/// Exception thrown when a visit upload fails.
class SyncApiException implements Exception {
  const SyncApiException(this.message, {this.isRetryable = true});

  final String message;
  final bool isRetryable;

  @override
  String toString() => 'SyncApiException: $message';
}

/// Contract for uploading a [Visit] to a backend endpoint.
abstract interface class VisitSyncApi {
  Future<void> uploadVisit(Visit visit);
}

/// Local stub simulating a remote backend with controllable connectivity.
class StubVisitSyncApi extends ChangeNotifier implements VisitSyncApi {
  StubVisitSyncApi({
    NetworkSimulationMode initialMode = NetworkSimulationMode.online,
    this.latency = const Duration(milliseconds: 450),
    Random? random,
  })  : _mode = initialMode,
        _random = random ?? Random();

  final Duration latency;
  final Random _random;
  final Set<String> _uploadedIds = <String>{};

  NetworkSimulationMode _mode;
  NetworkSimulationMode get mode => _mode;

  /// IDs that the stub server has accepted (idempotent by visit ID).
  Set<String> get uploadedIds => Set<String>.unmodifiable(_uploadedIds);

  void setMode(NetworkSimulationMode newMode) {
    if (_mode == newMode) return;
    _mode = newMode;
    notifyListeners();
  }

  @override
  Future<void> uploadVisit(Visit visit) async {
    if (latency > Duration.zero) {
      await Future<void>.delayed(latency);
    }

    switch (_mode) {
      case NetworkSimulationMode.offline:
        throw const SyncApiException('No signal — saved locally for retry');
      case NetworkSimulationMode.flaky:
        // Fail roughly 55% of requests in flaky mode to exercise retry logic.
        if (_random.nextDouble() < 0.55) {
          throw const SyncApiException('Connection dropped (503 timeout)');
        }
      case NetworkSimulationMode.online:
        break;
    }

    _uploadedIds.add(visit.id);
  }
}
