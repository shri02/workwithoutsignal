import 'dart:async';

import 'package:flutter/material.dart';
import 'package:works_without_signal/data/repositories/visit_repository.dart';
import 'package:works_without_signal/data/services/photo_service.dart';
import 'package:works_without_signal/data/services/visit_storage_service.dart';
import 'package:works_without_signal/data/services/visit_sync_api.dart';
import 'package:works_without_signal/ui/core/app_theme.dart';
import 'package:works_without_signal/ui/features/visits/view_models/today_visits_view_model.dart';
import 'package:works_without_signal/ui/features/visits/views/today_visits_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  final storageService = SharedPreferencesVisitStorageService();
  final syncApi = StubVisitSyncApi();
  final repository = VisitRepository(
    storageService: storageService,
    syncApi: syncApi,
  );
  final photoService = LocalPhotoService();
  final viewModel = TodayVisitsViewModel(
    repository: repository,
    syncApi: syncApi,
  );

  unawaited(repository.initialize());

  runApp(
    WorksWithoutSignalApp(
      viewModel: viewModel,
      photoService: photoService,
    ),
  );
}

class WorksWithoutSignalApp extends StatelessWidget {
  const WorksWithoutSignalApp({
    super.key,
    required this.viewModel,
    required this.photoService,
  });

  final TodayVisitsViewModel viewModel;
  final PhotoService photoService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Works Without Signal',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: TodayVisitsScreen(
        viewModel: viewModel,
        photoService: photoService,
      ),
    );
  }
}
