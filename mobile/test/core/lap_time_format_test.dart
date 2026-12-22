import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/core/formatting/lap_time_format.dart';

void main() {
  test('formats 78532 ms as 1:18.532', () {
    expect(formatLapTime(78532), '1:18.532');
  });

  test('formats 40001 ms as 0:40.001', () {
    expect(formatLapTime(40001), '0:40.001');
  });

  test('pads seconds and milliseconds', () {
    expect(formatLapTime(61005), '1:01.005');
  });

  test('never shows negative times', () {
    expect(formatLapTime(-5), '0:00.000');
  });

  test('formats the local date and time', () {
    expect(formatLocalDateTime(DateTime(2026, 1, 5, 9, 7)), '05/01/2026 09:07');
  });
}
