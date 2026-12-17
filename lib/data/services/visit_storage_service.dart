import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:works_without_signal/domain/models/visit.dart';

/// Persistence contract for locally stored [Visit] records.
abstract interface class VisitStorageService {
  Future<List<Visit>> loadVisits();
  Future<void> saveVisits(List<Visit> visits);
}

/// Persists visits as JSON in [SharedPreferences] so records survive restarts.
class SharedPreferencesVisitStorageService implements VisitStorageService {
  SharedPreferencesVisitStorageService({this._preferences});

  static const String storageKey = 'field_visits_v1';

  SharedPreferences? _preferences;

  Future<SharedPreferences> _getPrefs() async {
    return _preferences ??= await SharedPreferences.getInstance();
  }

  @override
  Future<List<Visit>> loadVisits() async {
    final prefs = await _getPrefs();
    final raw = prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) {
      return const [];
    }

    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(Visit.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> saveVisits(List<Visit> visits) async {
    final prefs = await _getPrefs();
    final encoded = jsonEncode(visits.map((v) => v.toJson()).toList());
    await prefs.setString(storageKey, encoded);
  }
}

/// In-memory storage implementation useful for unit and widget tests.
class InMemoryVisitStorageService implements VisitStorageService {
  InMemoryVisitStorageService([List<Visit> initialVisits = const []])
      : _visits = List<Visit>.from(initialVisits);

  List<Visit> _visits;

  @override
  Future<List<Visit>> loadVisits() async => List<Visit>.unmodifiable(_visits);

  @override
  Future<void> saveVisits(List<Visit> visits) async {
    _visits = List<Visit>.from(visits);
  }
}
