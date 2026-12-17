/// Possible outcomes recorded during a field shop visit.
enum VisitOutcome {
  orderPlaced('Order Placed'),
  followUpNeeded('Follow-up'),
  notInterested('Not Interested'),
  shopClosed('Shop Closed');

  const VisitOutcome(this.label);

  /// Human-readable label shown in the UI.
  final String label;

  static VisitOutcome fromName(String? name) {
    return VisitOutcome.values.firstWhere(
      (outcome) => outcome.name == name,
      orElse: () => VisitOutcome.followUpNeeded,
    );
  }
}

/// Synchronization state of a locally persisted [Visit].
enum SyncStatus {
  pending('Pending sync'),
  syncing('Syncing'),
  synced('Synced'),
  failed('Sync failed');

  const SyncStatus(this.label);

  /// Human-readable status text.
  final String label;

  static SyncStatus fromName(String? name) {
    return SyncStatus.values.firstWhere(
      (status) => status.name == name,
      orElse: () => SyncStatus.pending,
    );
  }
}

/// Immutable record of a single field agent shop visit.
class Visit {
  const Visit({
    required this.id,
    required this.shopName,
    required this.outcome,
    required this.note,
    required this.createdAt,
    this.photoPath,
    this.syncStatus = SyncStatus.pending,
    this.retryCount = 0,
    this.lastError,
    this.syncedAt,
  });

  final String id;
  final String shopName;
  final VisitOutcome outcome;
  final String note;
  final String? photoPath;
  final DateTime createdAt;
  final SyncStatus syncStatus;
  final int retryCount;
  final String? lastError;
  final DateTime? syncedAt;

  /// Returns true if this visit was logged on the same local calendar day as [reference].
  bool isOnDay(DateTime reference) {
    final localCreated = createdAt.toLocal();
    final localReference = reference.toLocal();
    return localCreated.year == localReference.year &&
        localCreated.month == localReference.month &&
        localCreated.day == localReference.day;
  }

  bool get needsSync =>
      syncStatus == SyncStatus.pending || syncStatus == SyncStatus.failed;

  Visit copyWith({
    String? id,
    String? shopName,
    VisitOutcome? outcome,
    String? note,
    String? photoPath,
    bool clearPhotoPath = false,
    DateTime? createdAt,
    SyncStatus? syncStatus,
    int? retryCount,
    String? lastError,
    bool clearLastError = false,
    DateTime? syncedAt,
    bool clearSyncedAt = false,
  }) {
    return Visit(
      id: id ?? this.id,
      shopName: shopName ?? this.shopName,
      outcome: outcome ?? this.outcome,
      note: note ?? this.note,
      photoPath: clearPhotoPath ? null : (photoPath ?? this.photoPath),
      createdAt: createdAt ?? this.createdAt,
      syncStatus: syncStatus ?? this.syncStatus,
      retryCount: retryCount ?? this.retryCount,
      lastError: clearLastError ? null : (lastError ?? this.lastError),
      syncedAt: clearSyncedAt ? null : (syncedAt ?? this.syncedAt),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'shopName': shopName,
      'outcome': outcome.name,
      'note': note,
      'photoPath': photoPath,
      'createdAt': createdAt.toIso8601String(),
      'syncStatus': syncStatus.name,
      'retryCount': retryCount,
      'lastError': lastError,
      'syncedAt': syncedAt?.toIso8601String(),
    };
  }

  factory Visit.fromJson(Map<String, dynamic> json) {
    return Visit(
      id: json['id'] as String,
      shopName: json['shopName'] as String? ?? '',
      outcome: VisitOutcome.fromName(json['outcome'] as String?),
      note: json['note'] as String? ?? '',
      photoPath: json['photoPath'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      syncStatus: SyncStatus.fromName(json['syncStatus'] as String?),
      retryCount: json['retryCount'] as int? ?? 0,
      lastError: json['lastError'] as String?,
      syncedAt: json['syncedAt'] != null
          ? DateTime.tryParse(json['syncedAt'] as String)
          : null,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Visit &&
        other.id == id &&
        other.shopName == shopName &&
        other.outcome == outcome &&
        other.note == note &&
        other.photoPath == photoPath &&
        other.createdAt == createdAt &&
        other.syncStatus == syncStatus &&
        other.retryCount == retryCount &&
        other.lastError == lastError &&
        other.syncedAt == syncedAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        shopName,
        outcome,
        note,
        photoPath,
        createdAt,
        syncStatus,
        retryCount,
        lastError,
        syncedAt,
      );
}
