import 'package:flutter/foundation.dart';

enum SyncStatus { pending, synced, rejected }

@immutable
final class LapRecord {
  const LapRecord({
    required this.id,
    required this.driverId,
    required this.trackId,
    required this.lapMs,
    required this.recordedAt,
    required this.syncStatus,
    this.rejectCode,
    this.rejectMessage,
    this.syncedAt,
  });

  final String id;
  final String driverId;
  final String trackId;
  final int lapMs;
  final DateTime recordedAt;
  final SyncStatus syncStatus;
  final String? rejectCode;
  final String? rejectMessage;
  final DateTime? syncedAt;

  LapRecord copyWith({
    SyncStatus? syncStatus,
    String? rejectCode,
    String? rejectMessage,
    DateTime? syncedAt,
  }) {
    return LapRecord(
      id: id,
      driverId: driverId,
      trackId: trackId,
      lapMs: lapMs,
      recordedAt: recordedAt,
      syncStatus: syncStatus ?? this.syncStatus,
      rejectCode: rejectCode ?? this.rejectCode,
      rejectMessage: rejectMessage ?? this.rejectMessage,
      syncedAt: syncedAt ?? this.syncedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is LapRecord &&
        other.id == id &&
        other.driverId == driverId &&
        other.trackId == trackId &&
        other.lapMs == lapMs &&
        other.recordedAt == recordedAt &&
        other.syncStatus == syncStatus &&
        other.rejectCode == rejectCode &&
        other.rejectMessage == rejectMessage &&
        other.syncedAt == syncedAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        driverId,
        trackId,
        lapMs,
        recordedAt,
        syncStatus,
        rejectCode,
        rejectMessage,
        syncedAt,
      );
}
