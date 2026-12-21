String formatLapTime(int lapMs) {
  final safeMs = lapMs < 0 ? 0 : lapMs;
  final minutes = safeMs ~/ Duration.millisecondsPerMinute;
  final seconds = (safeMs % Duration.millisecondsPerMinute) ~/ Duration.millisecondsPerSecond;
  final millis = safeMs % Duration.millisecondsPerSecond;
  return '$minutes:${seconds.toString().padLeft(2, '0')}.${millis.toString().padLeft(3, '0')}';
}

String formatLocalClock(DateTime instant) {
  final local = instant.toLocal();
  return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
}
