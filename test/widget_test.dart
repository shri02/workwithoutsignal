import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:works_without_signal/data/repositories/visit_repository.dart';
import 'package:works_without_signal/data/services/photo_service.dart';
import 'package:works_without_signal/data/services/visit_storage_service.dart';
import 'package:works_without_signal/data/services/visit_sync_api.dart';
import 'package:works_without_signal/main.dart';
import 'package:works_without_signal/ui/features/visits/view_models/today_visits_view_model.dart';

class _NoOpPhotoService implements PhotoService {
  @override
  Future<String?> captureShopPhoto() async => null;

  @override
  Future<void> deletePhoto(String? path) async {}

  @override
  Future<String?> pickShopPhotoFromGallery() async => null;
}

Future<({WorksWithoutSignalApp app, VisitRepository repository})> _buildTestApp({
  NetworkSimulationMode initialMode = NetworkSimulationMode.online,
}) async {
  final prefs = await SharedPreferences.getInstance();
  final storage = SharedPreferencesVisitStorageService(preferences: prefs);
  final syncApi = StubVisitSyncApi(
    initialMode: initialMode,
    latency: Duration.zero,
  );
  final repository = VisitRepository(
    storageService: storage,
    syncApi: syncApi,
    retryPolicy: const RetryPolicy(maxAutoAttempts: 0),
  );
  await repository.initialize(triggerSync: false);
  final viewModel = TodayVisitsViewModel(
    repository: repository,
    syncApi: syncApi,
  );
  return (
    app: WorksWithoutSignalApp(
      viewModel: viewModel,
      photoService: _NoOpPhotoService(),
    ),
    repository: repository,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
    'logs visit offline, survives restart, and syncs when signal returns',
    (WidgetTester tester) async {
      final firstRun = await _buildTestApp(
        initialMode: NetworkSimulationMode.offline,
      );
      await tester.pumpWidget(firstRun.app);
      await tester.pumpAndSettle();

      expect(find.text('No visits logged today'), findsOneWidget);

      // Navigate to Log Visit screen.
      await tester.tap(find.text('Log Visit'));
      await tester.pumpAndSettle();

      // Validation prevents empty shop name.
      await tester.tap(find.byKey(const Key('save_visit_button')));
      await tester.pump();
      expect(find.text('Please enter the shop name'), findsOneWidget);

      // Fill out the form and submit offline.
      await tester.enterText(
        find.byKey(const Key('shop_name_field')),
        'Corner Bakery',
      );
      await tester.tap(find.text('Follow-up'));
      await tester.enterText(
        find.byKey(const Key('visit_note_field')),
        'Needs restock next week',
      );
      await tester.tap(find.byKey(const Key('save_visit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Corner Bakery'), findsOneWidget);
      expect(find.text('Needs restock next week'), findsOneWidget);
      expect(find.text('Retry #1'), findsOneWidget);

      // Simulate app restart with fresh repository/app reading SharedPreferences.
      final secondRun = await _buildTestApp(
        initialMode: NetworkSimulationMode.offline,
      );
      await tester.pumpWidget(secondRun.app);
      await tester.pumpAndSettle();

      expect(find.text('Corner Bakery'), findsOneWidget);
      expect(find.text('Retry #1'), findsOneWidget);

      // Switch signal back to Online and confirm automatic sync completes.
      await tester.tap(find.text('Online'));
      await tester.pumpAndSettle();

      expect(find.text('Synced'), findsWidgets);
      expect(find.text('Retry #1'), findsNothing);
    },
  );
}
