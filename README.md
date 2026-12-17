# Works Without Signal

An offline-first Flutter field-visit app for shop agents working in areas with intermittent or absent network coverage.

## Run with one command

```bash
flutter run
```

To run the unit and widget tests:

```bash
flutter test
```

## What's implemented

### Core
- **Today's Visits screen** (`lib/ui/features/visits/views/today_visits_screen.dart`)
  - Shows all visits logged on today's local calendar date with shop name, outcome badge, timestamp, note, and sync state (`Queued`, `Syncing`, `Synced`, or `Retry #N` with error details and a manual `Retry` action).
  - Includes an in-app **Signal** switcher (`Online`, `No Signal`, `Flaky Signal`) backed by a local sync stub (`StubVisitSyncApi`) so offline saving, intermittent failures, and automatic flush-on-reconnect can be tested immediately on any simulator or emulator.
- **Log Visit screen** (`lib/ui/features/visits/views/log_visit_screen.dart`)
  - Captures **Shop name** (validated), **Outcome** (`Order Placed`, `Follow-up`, `Not Interested`, `Shop Closed`), and **Note**.
  - Saves immediately to local storage first (never blocked on network), then queues/syncs in the background.
- **Local persistence & crash recovery**
  - Visits persist to device storage via `SharedPreferencesVisitStorageService` (`lib/data/services/visit_storage_service.dart`), surviving full app restarts.
  - On startup, `VisitRepository.initialize()` resets any visit left mid-upload (`SyncStatus.syncing`) back to `SyncStatus.pending` so nothing is orphaned after an unexpected termination.
- **Sync & retry engine** (`lib/data/repositories/visit_repository.dart`)
  - Coalesces concurrent sync triggers so the same visit is never double-uploaded.
  - Tracks `retryCount` and `lastError`, schedules exponential backoff retries (`RetryPolicy`), and flushes queued visits immediately when signal returns.

### Stretches included
- **Shop-front photo attachment**: Agents can take a photo or pick one from the gallery (`LocalPhotoService` via `image_picker` + `path_provider`), stored in the app's documents directory so thumbnails remain available after restarts.
- **Automated tests**:
  - `test/data/visit_repository_test.dart`: Covers persistence across restarts, today-only filtering, interrupted-sync recovery, failure + manual retry, exponential backoff auto-retry, and concurrent sync coalescing.
  - `test/widget_test.dart`: End-to-end UI flow logging a visit offline, simulating an app restart, and syncing when signal returns.

## Architecture

```text
lib/
├── domain/models/visit.dart                                  # Immutable Visit, VisitOutcome, SyncStatus
├── data/
│   ├── services/visit_storage_service.dart                   # Local JSON persistence (SharedPreferences)
│   ├── services/visit_sync_api.dart                          # Stub sync endpoint + Online/Offline/Flaky modes
│   ├── services/photo_service.dart                           # Camera/gallery capture persisted to app docs
│   └── repositories/visit_repository.dart                    # Local-first queue, crash recovery & backoff retry
└── ui/
    ├── core/app_theme.dart                                   # High-contrast Material 3 theme
    └── features/visits/
        ├── view_models/today_visits_view_model.dart          # ChangeNotifier binding repo + signal mode
        └── views/
            ├── today_visits_screen.dart                      # Screen 1: Today's visits & sync status
            └── log_visit_screen.dart                         # Screen 2: Log visit form
```

## One thing I'd change & what I'd do next

- **One thing I'd change:** Replace the single JSON blob in `SharedPreferences` (`SharedPreferencesVisitStorageService`) with a proper local SQLite database (`sqflite` or `drift`) backed by an explicit outbox table. Serializing the whole visit list on every state transition is simple and reliable for a day's visits, but doesn't scale cleanly once months of history or partial field updates accumulate.
- **What I'd do next:**
  1. **Real connectivity & OS background sync:** Pair `connectivity_plus` reachability events with `workmanager` (Android) / `BGTaskScheduler` (iOS) so queued visits upload even when the app isn't in the foreground.
  2. **Idempotent backend contract & multipart photo upload:** Send client-generated UUIDs (`Idempotency-Key`) and upload attached photos separately to object storage before committing the visit payload, retrying only failed steps.
  3. **Yesterday / history filter & edit support:** Let agents inspect previous days' unsynced visits or edit a visit note before it has synced.
