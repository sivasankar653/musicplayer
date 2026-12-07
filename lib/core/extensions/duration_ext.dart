extension DurationExtension on Duration {
  String toReadable() {
    final h = inHours;
    final m = inMinutes.remainder(60).toString().padLeft(h > 0 ? 2 : 1, '0');
    final s = inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  String toShortReadable() {
    final m = inMinutes.remainder(60).toString().padLeft(1, '0');
    final s = inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  String toHoursMinutes() {
    final h = inHours;
    final m = inMinutes.remainder(60);
    if (h > 0 && m > 0) return '${h}h ${m}m';
    if (h > 0) return '${h}h';
    return '${m}m';
  }
}

extension NullableDurationExtension on Duration? {
  String toReadable() => this?.toReadable() ?? '0:00';
  String toShortReadable() => this?.toShortReadable() ?? '0:00';
}
