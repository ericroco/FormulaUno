String formatLapTime(int lapMs) {
  final safeMs = lapMs < 0 ? 0 : lapMs;
  final minutes = safeMs ~/ Duration.millisecondsPerMinute;
  final seconds = (safeMs % Duration.millisecondsPerMinute) ~/ Duration.millisecondsPerSecond;
  final millis = safeMs % Duration.millisecondsPerSecond;
  return '$minutes:${seconds.toString().padLeft(2, '0')}.${millis.toString().padLeft(3, '0')}';
}

String formatLocalDateTime(DateTime instant) {
  final local = instant.toLocal();
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  final date = '${twoDigits(local.day)}/${twoDigits(local.month)}/${local.year}';
  return '$date ${twoDigits(local.hour)}:${twoDigits(local.minute)}';
}
