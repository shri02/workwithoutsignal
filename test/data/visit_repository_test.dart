import 'package:flutter_test/flutter_test.dart';
import 'package:works_without_signal/data/repositories/visit_repository.dart';
import 'package:works_without_signal/data/services/visit_storage_service.dart';
import 'package:works_without_signal/data/services/visit_sync_api.dart';
import 'package:works_without_signal/domain/models/visit.dart';

class _ScriptedSyncApi implements VisitSyncApi {
  _ScriptedSyncApi({
    this.failuresBeforeSuccess = 0,
    this.delay = Duration.zero,
  });

  int failuresBeforeSuccess;
  Duration delay;
  int uploadCalls = 0;
  final Map<String, int> callsByVisitId = <String, int>{};

  @override
  Future<void> uploadVisit(Visit visit) async {
    uploadCalls++;
    callsByVisitId[visit.id] = (callsByVisitId[visit.id] ?? 0) + 1;
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    if (failuresBeforeSuccess > 0) {
      failuresBeforeSuccess--;
      throw const SyncApiException('Simulated network drop');
    }
  }
}

void main() {
  group('RetryPolicy', () {
    test('computes exponential backoff capped at maxDelay', () {
      const policy = RetryPolicy(
        baseDelay: Duration(seconds: 2),
        maxDelay: Duration(seconds: 10),
      );

      expect(policy.delayForAttempt(1), const Duration(seconds: 2));
      expect(policy.delayForAttempt(2), const Duration(seconds: 4));
      expect(policy.delayForAttempt(3), const Duration(seconds: 8));
      expect(policy.delayForAttempt(4), const Duration(seconds: 10));
    });
  });

  group('VisitRepository offline persistence, sync, and retry', () {
    test('persists visits across repository restart and filters to today', () async {
      final now = DateTime(2026, 12, 17, 10, 30);
      final yesterdayVisit = Visit(
        id: 'old_1',
        shopName: 'Yesterday Shop',
        outcome: VisitOutcome.orderPlaced,
        note: 'From yesterday',
        createdAt: DateTime(2026, 12, 16, 17, 0),
        syncStatus: SyncStatus.synced,
      );

      final storage = InMemoryVisitStorageService([yesterdayVisit]);
      final api = _ScriptedSyncApi(failuresBeforeSuccess: 1);

      final firstRunRepo = VisitRepository(
        storageService: storage,
        syncApi: api,
        retryPolicy: const RetryPolicy(maxAutoAttempts: 0),
        now: () => now,
      );
      await firstRunRepo.initialize(triggerSync: false);
      await firstRunRepo.logVisit(
        shopName: 'Sunrise Grocers',
        outcome: VisitOutcome.followUpNeeded,
        note: 'Owner asked to call Friday',
        autoSync: false,
      );

      // Simulate cold restart with a fresh repository reading from the same storage.
      final restartedRepo = VisitRepository(
        storageService: storage,
        syncApi: api,
        retryPolicy: const RetryPolicy(maxAutoAttempts: 0),
        now: () => now,
      );
      await restartedRepo.initialize(triggerSync: false);

      expect(restartedRepo.allVisits.length, 2);
      expect(restartedRepo.todayVisits.length, 1);
      expect(restartedRepo.todayVisits.single.shopName, 'Sunrise Grocers');
      expect(restartedRepo.todayVisits.single.syncStatus, SyncStatus.pending);
    });

    test('recovers visits left in syncing state after an abrupt restart', () async {
      final now = DateTime(2026, 12, 17, 11, 0);
      final interrupted = Visit(
        id: 'visit_interrupted',
        shopName: 'Mid-Sync Mart',
        outcome: VisitOutcome.orderPlaced,
        note: 'App died mid upload',
        createdAt: now,
        syncStatus: SyncStatus.syncing,
      );
      final storage = InMemoryVisitStorageService([interrupted]);
      final api = _ScriptedSyncApi();

      final repo = VisitRepository(
        storageService: storage,
        syncApi: api,
        now: () => now,
      );

      await repo.initialize(triggerSync: true);

      expect(api.uploadCalls, 1);
      expect(repo.todayVisits.single.syncStatus, SyncStatus.synced);
      expect(repo.todayVisits.single.syncedAt, now);
    });

    test('marks failed sync with retry count and recovers on retry', () async {
      final now = DateTime(2026, 12, 17, 12, 0);
      final storage = InMemoryVisitStorageService();
      final api = _ScriptedSyncApi(failuresBeforeSuccess: 1);

      final repo = VisitRepository(
        storageService: storage,
        syncApi: api,
        retryPolicy: const RetryPolicy(maxAutoAttempts: 0),
        now: () => now,
      );
      await repo.initialize(triggerSync: false);

      final visit = await repo.logVisit(
        shopName: 'Harbor Pharmacy',
        outcome: VisitOutcome.orderPlaced,
        note: '2 boxes ordered',
        autoSync: false,
      );

      await repo.syncPendingVisits();

      final failedVisit = repo.todayVisits.single;
      expect(failedVisit.syncStatus, SyncStatus.failed);
      expect(failedVisit.retryCount, 1);
      expect(failedVisit.lastError, 'Simulated network drop');

      // Retry after signal stabilizes.
      await repo.retryVisit(visit.id);

      final syncedVisit = repo.todayVisits.single;
      expect(syncedVisit.syncStatus, SyncStatus.synced);
      expect(syncedVisit.retryCount, 1);
      expect(syncedVisit.lastError, isNull);
      expect(syncedVisit.syncedAt, now);

      // Subsequent syncs should skip already-synced items.
      await repo.syncPendingVisits();
      expect(api.uploadCalls, 2);
    });

    test('automatically retries failed visits after backoff delay', () async {
      final now = DateTime(2026, 12, 17, 13, 0);
      final storage = InMemoryVisitStorageService();
      final api = _ScriptedSyncApi(failuresBeforeSuccess: 2);

      final repo = VisitRepository(
        storageService: storage,
        syncApi: api,
        retryPolicy: const RetryPolicy(
          baseDelay: Duration(milliseconds: 20),
          maxDelay: Duration(milliseconds: 40),
          maxAutoAttempts: 3,
        ),
        now: () => now,
      );
      await repo.initialize(triggerSync: false);

      await repo.logVisit(
        shopName: 'Valley Hardware',
        outcome: VisitOutcome.shopClosed,
        note: 'Shutter down at noon',
        autoSync: true,
      );

      // Wait briefly for initial fail + 2 automatic retries.
      await Future<void>.delayed(const Duration(milliseconds: 180));

      final updated = repo.todayVisits.single;
      expect(updated.syncStatus, SyncStatus.synced);
      expect(updated.retryCount, 2);
      expect(api.uploadCalls, 3);
      repo.dispose();
    });

    test('coalesces concurrent sync calls without double-uploading', () async {
      final now = DateTime(2026, 12, 17, 14, 0);
      final storage = InMemoryVisitStorageService();
      final api = _ScriptedSyncApi(delay: const Duration(milliseconds: 30));

      final repo = VisitRepository(
        storageService: storage,
        syncApi: api,
        now: () => now,
      );
      await repo.initialize(triggerSync: false);

      final visit = await repo.logVisit(
        shopName: 'Station Newsstand',
        outcome: VisitOutcome.notInterested,
        autoSync: false,
      );

      await Future.wait([
        repo.syncPendingVisits(),
        repo.syncPendingVisits(),
      ]);

      expect(api.callsByVisitId[visit.id], 1);
      expect(repo.todayVisits.single.syncStatus, SyncStatus.synced);
    });
  });
}
