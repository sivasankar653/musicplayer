import 'package:flutter_test/flutter_test.dart';
import 'package:musicplayer/core/extensions/duration_ext.dart';

void main() {
  group('DurationExtension', () {
    test('formats minutes and seconds properly', () {
      const d = Duration(minutes: 3, seconds: 45);
      expect(d.toReadable(), '3:45');
      expect(d.toShortReadable(), '3:45');
    });

    test('formats hours, minutes and seconds properly', () {
      const d = Duration(hours: 1, minutes: 2, seconds: 3);
      expect(d.toReadable(), '1:02:03');
    });

    test('formats toHoursMinutes correctly', () {
      const d1 = Duration(hours: 2, minutes: 15);
      expect(d1.toHoursMinutes(), '2h 15m');

      const d2 = Duration(hours: 1);
      expect(d2.toHoursMinutes(), '1h');

      const d3 = Duration(minutes: 42);
      expect(d3.toHoursMinutes(), '42m');
    });

    test('handles zero duration', () {
      const d = Duration.zero;
      expect(d.toReadable(), '0:00');
      expect(d.toShortReadable(), '0:00');
    });

    test('handles nullable durations gracefully', () {
      const Duration? nullDuration = null;
      expect(nullDuration.toReadable(), '0:00');
      expect(nullDuration.toShortReadable(), '0:00');
    });
  });
}
