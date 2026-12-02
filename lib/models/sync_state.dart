class SyncState {
  final String deviceId;
  final DateTime? lastSyncAt;
  final int pendingSugarRecords;
  final int pendingFoodEntries;
  final int pendingManualProducts;
  final int pendingDeletions;
  final String? lastError;
  final List<SyncLogEntry> logs;

  SyncState({
    required this.deviceId,
    this.lastSyncAt,
    this.pendingSugarRecords = 0,
    this.pendingFoodEntries = 0,
    this.pendingManualProducts = 0,
    this.pendingDeletions = 0,
    this.lastError,
    this.logs = const [],
  });

  SyncState copyWith({
    String? deviceId,
    DateTime? lastSyncAt,
    int? pendingSugarRecords,
    int? pendingFoodEntries,
    int? pendingManualProducts,
    int? pendingDeletions,
    String? lastError,
    List<SyncLogEntry>? logs,
  }) => SyncState(
    deviceId: deviceId ?? this.deviceId,
    lastSyncAt: lastSyncAt ?? this.lastSyncAt,
    pendingSugarRecords: pendingSugarRecords ?? this.pendingSugarRecords,
    pendingFoodEntries: pendingFoodEntries ?? this.pendingFoodEntries,
    pendingManualProducts: pendingManualProducts ?? this.pendingManualProducts,
    pendingDeletions: pendingDeletions ?? this.pendingDeletions,
    lastError: lastError ?? this.lastError,
    logs: logs ?? this.logs,
  );
}

class SyncLogEntry {
  final DateTime timestamp;
  final String message;
  final bool isError;
  SyncLogEntry({required this.timestamp, required this.message, this.isError = false});
}
