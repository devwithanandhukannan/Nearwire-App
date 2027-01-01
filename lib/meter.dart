// Speed and time remaining, worked out from progress reports.

import 'dart:math';

class Meter {
  Meter({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  /// Recent (time, bytes done) pairs, covering about [_window].
  final List<(DateTime, int)> _samples = [];
  static const _window = Duration(seconds: 2);

  /// Speed over time, for the graph. Newest last.
  final List<double> history = [];

  double current = 0;
  double peak = 0;
  double _smooth = 0;
  int _moved = 0;
  Duration _active = Duration.zero;
  int? _done;

  /// Bytes per second over the whole transfer, pauses left out.
  double get average =>
      _active.inMilliseconds == 0 ? 0 : _moved * 1000 / _active.inMilliseconds;

  Duration get active => _active;

  void add(int done) {
    final now = _clock();
    if (_samples.isNotEmpty) {
      final dt = now.difference(_samples.last.$1);
      _active += dt;
      // A resumed transfer can report less than before; never count that back.
      _moved += max(0, done - _done!);
    }
    _done = done;
    _samples.add((now, done));
    while (_samples.length > 2 && now.difference(_samples[1].$1) >= _window) {
      _samples.removeAt(0);
    }
    final (first, from) = _samples.first;
    final span = now.difference(first).inMilliseconds;
    // Too short a span gives wild numbers.
    if (span < 300) return;
    current = max(0, done - from) * 1000 / span;
    peak = max(peak, current);
    // Each report moves the smoothed speed more the longer it covers.
    final dt = _samples.length < 2
        ? 0.0
        : now.difference(_samples[_samples.length - 2].$1).inMilliseconds /
              1000;
    _smooth = _smooth == 0
        ? current
        : _smooth + (current - _smooth) * (1 - exp(-dt / 4));
    history.add(current);
    if (history.length > 60) history.removeAt(0);
  }

  /// Forget the recent past, so a pause does not count as slowness.
  void pause() {
    _samples.clear();
    current = 0;
  }

  /// Mostly the smoothed recent speed, steadied by the average.
  Duration? remaining(int total) {
    final done = _done;
    if (done == null || _active < const Duration(seconds: 1)) return null;
    final rate = 0.75 * _smooth + 0.25 * average;
    if (rate < 1) return null;
    return Duration(seconds: (max(0, total - done) / rate).ceil());
  }
}

String speed(double bytesPerSecond) {
  if (bytesPerSecond >= 1 << 30) {
    return '${(bytesPerSecond / (1 << 30)).toStringAsFixed(2)} GB/s';
  }
  if (bytesPerSecond >= 1 << 20) {
    return '${(bytesPerSecond / (1 << 20)).toStringAsFixed(1)} MB/s';
  }
  return '${(bytesPerSecond / 1024).round()} KB/s';
}

String duration(Duration d) {
  if (d.inSeconds < 60) return '${max(1, d.inSeconds)} s';
  if (d.inMinutes < 60) return '${d.inMinutes} min ${d.inSeconds % 60} s';
  return '${d.inHours} h ${d.inMinutes % 60} min';
}
