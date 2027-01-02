// Speed and time left, the same rules as the design's meter.js, so the numbers
// do not jump around:
// - "now" speed is smoothed over about 0.8 s, so it can be read
// - time left uses a steadier 6 s average, blended with the last known speed
//   to that device for the first 3 s
// - the time shown counts down by itself and only corrects when it is more
//   than 12% (or 1 s) out

import 'dart:math';

class Meter {
  Meter(this.total, [this.files = 1, this.prior = 0]);

  /// Bytes in the whole transfer.
  int total;
  final int files;

  /// Bytes per second last time, or 0.
  final double prior;

  double done = 0, seconds = 0;

  /// The best speed over any [_span] seconds, or 0 before that much has passed.
  /// The engine reports in steps of 4 MB, so over one second this would count
  /// steps (34, 67, 101 Mbps…) instead of measuring speed.
  double peak = 0;
  static const _span = 5;
  double _fast = 0, _steady = 0, _skipped = 0;
  double? _left;
  bool _fixing = false;
  final List<(double, double)> _window = [];

  /// [bytes] were already there, from an earlier try. They are done, but did
  /// not move now, so they say nothing about speed.
  void skip(num bytes) {
    final before = done;
    done = min(total.toDouble(), done + bytes);
    _skipped += done - before;
  }

  /// [bytes] moved during the last [dt] seconds.
  void add(num bytes, double dt) {
    if (dt <= 0) return;
    done = min(total.toDouble(), done + bytes);
    seconds += dt;
    final v = bytes / dt;
    double mix(double k) => 1 - exp(-dt / k);
    _fast += (v - _fast) * mix(.8);
    _steady += (v - _steady) * mix(6);
    _window.add((seconds, bytes.toDouble()));
    while (_window.isNotEmpty && _window.first.$1 <= seconds - _span + 1e-6) {
      _window.removeAt(0);
    }
    if (seconds >= _span) {
      peak = max(peak, _window.fold(0.0, (sum, x) => sum + x.$2) / _span);
    }
    final steady = _steady / (1 - exp(-seconds / 6));
    final trust = prior > 0 ? min(1.0, seconds / 3) : 1.0;
    final speed = prior * (1 - trust) + steady * trust;
    final rest = total - done;
    final raw = speed > 0
        ? rest / speed + files * (rest / max(1, total)) * .004
        : double.infinity;
    final left = _left;
    if (left == null || !left.isFinite) {
      _left = raw;
      return;
    }
    var next = max(0.0, left - dt);
    final off = (raw - next).abs();
    if (off > max(1, raw * .12)) _fixing = true;
    if (off < max(.3, raw * .03)) _fixing = false;
    if (_fixing && raw.isFinite) next += (raw - next) * .25;
    _left = next;
  }

  double get now => seconds > 0 ? _fast / (1 - exp(-seconds / .8)) : 0;
  double get average => seconds > 0 ? (done - _skipped) / seconds : 0;

  /// Whether [left] is worth showing.
  bool get ready => (prior > 0 || seconds > 1) && (_left?.isFinite ?? false);

  /// Seconds still to go.
  double get left => _left ?? double.infinity;
}
