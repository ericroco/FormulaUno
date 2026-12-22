import '../../race/domain/lap_record.dart';
import 'leaderboard_entry.dart';

const _pointsByPosition = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1];

typedef _BestTime = ({String driverId, int lapMs, int serverPosition, LapRecord? localLap});

List<LeaderboardEntry> combineWithLocalLaps({
  required List<LeaderboardEntry> downloaded,
  required List<LapRecord> localLaps,
}) {
  final serverTimes = <String, _BestTime>{
    for (final entry in downloaded)
      entry.driverId: (
        driverId: entry.driverId,
        lapMs: entry.bestLapMs,
        serverPosition: entry.position,
        localLap: null,
      ),
  };
  final bestTimes = localLaps.fold(serverTimes, _withLocalLap).values.toList()..sort(_compareTimes);
  return [
    for (final (index, best) in bestTimes.indexed)
      LeaderboardEntry(
        position: index + 1,
        driverId: best.driverId,
        bestLapMs: best.lapMs,
        points: index < _pointsByPosition.length ? _pointsByPosition[index] : 0,
        isProvisional: best.localLap != null,
      ),
  ];
}

Map<String, _BestTime> _withLocalLap(Map<String, _BestTime> bestTimes, LapRecord lap) {
  final candidate = (driverId: lap.driverId, lapMs: lap.lapMs, serverPosition: 0, localLap: lap);
  final current = bestTimes[lap.driverId];
  final improves = current == null || _compareTimes(candidate, current) < 0;
  return improves ? {...bestTimes, lap.driverId: candidate} : bestTimes;
}

int _compareTimes(_BestTime first, _BestTime second) {
  final byTime = first.lapMs.compareTo(second.lapMs);
  if (byTime != 0) {
    return byTime;
  }
  final firstLap = first.localLap;
  final secondLap = second.localLap;
  if (firstLap == null && secondLap == null) {
    return first.serverPosition.compareTo(second.serverPosition);
  }
  if (firstLap == null || secondLap == null) {
    return firstLap == null ? -1 : 1;
  }
  final byDate = firstLap.recordedAt.compareTo(secondLap.recordedAt);
  return byDate != 0 ? byDate : firstLap.id.compareTo(secondLap.id);
}
