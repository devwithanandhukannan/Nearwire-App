// What has moved, how fast, and what the received files take up.

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../app.dart';
import '../library.dart';
import '../meter.dart';
import '../model.dart' show size;
import '../motion.dart';
import '../settings.dart';
import '../theme.dart';
import '../ui.dart';
import 'files_page.dart' show day;

class ActivityPage extends StatefulWidget {
  const ActivityPage(this.app, {super.key, required this.wide});
  final App app;
  final bool wide;

  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  Map<Category, int>? _sums;
  int? _free;
  int _seen = -1;

  App get app => widget.app;

  Future<void> _load() async {
    final root = app.model.saveTo;
    if (root == null) return;
    final entries = await app.services.list(root);
    final free = app.model.freeSpace;
    if (mounted) {
      setState(() {
        _sums = totals(entries);
        _free = free;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_seen != app.model.libraryVersion) {
      _seen = app.model.libraryVersion;
      _load();
    }
    final history = app.model.history;
    final done = history.where((r) => r.ok);
    int moved(bool sending) => done
        .where((r) => r.sending == sending)
        .fold(0, (sum, r) => sum + r.bytes);
    double best(bool sending) => done
        .where((r) => r.sending == sending)
        .fold(0.0, (top, r) => r.peak > top ? r.peak : top);
    final side = widget.wide ? 32.0 : 18.0;
    final stats = [
      _stat('Sent', size(moved(true)), Icons.arrow_upward_rounded),
      _stat('Received', size(moved(false)), Icons.arrow_downward_rounded),
      _stat(
        'Best upload',
        best(true) == 0 ? '—' : speed(best(true)),
        Icons.speed_rounded,
      ),
      _stat(
        'Best download',
        best(false) == 0 ? '—' : speed(best(false)),
        Icons.speed_rounded,
      ),
    ];
    return ListView(
      padding: EdgeInsets.fromLTRB(
        side,
        widget.wide ? 28 : 12,
        side,
        app.dockSpace,
      ),
      children: [
        const Heading('Activity'),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (context, box) {
            final columns = box.maxWidth >= 700 ? 4 : 2;
            final width = (box.maxWidth - 12 * (columns - 1)) / columns;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final (i, s) in stats.indexed)
                  SizedBox(width: width, child: s)
                      .animate()
                      .fadeIn(delay: Duration(milliseconds: 60 * i))
                      .slideY(begin: 0.2, curve: smooth),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        _storage(context),
        const SizedBox(height: 14),
        _history(context, history),
      ],
    );
  }

  Widget _stat(String label, String value, IconData icon) => Builder(
    builder: (context) {
      final p = Palette.of(context);
      return Panel(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 19, color: p.accent),
            const SizedBox(height: 10),
            FittedBox(child: Text(value, style: type(22, p.text, 700))),
            Text(label, style: type(12, p.muted, 500)),
          ],
        ),
      );
    },
  );

  /// One bar split by kind of file, with the sizes listed under it.
  Widget _storage(BuildContext context) {
    final p = Palette.of(context);
    final sums = _sums ?? {for (final c in Category.values) c: 0};
    final total = sums.values.fold(0, (a, b) => a + b);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Storage', style: type(19, p.text, 700))),
              Text(
                _free == null
                    ? size(total)
                    : '${size(total)} used · ${size(_free!)} free',
                style: type(13, p.muted),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: total == 0 ? 0 : 1),
            duration: const Duration(milliseconds: 900),
            curve: smooth,
            builder: (_, grow, _) => ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                height: 22,
                color: p.soft,
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: grow,
                  heightFactor: 1,
                  child: Row(
                    children: [
                      for (final c in Category.values)
                        if (sums[c]! > 0)
                          Expanded(
                            // A sliver stays visible for the smallest kinds.
                            flex: (sums[c]! * 1000 ~/ total).clamp(12, 1000),
                            child: Container(
                              margin: const EdgeInsets.only(right: 2),
                              color: categoryColors[c],
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (final c in Category.values)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  Icon(Icons.circle, size: 10, color: categoryColors[c]),
                  const SizedBox(width: 12),
                  Expanded(child: Text(c.label, style: type(14, p.text, 500))),
                  Text(size(sums[c]!), style: type(14, p.muted)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _history(BuildContext context, List<Record> history) {
    final p = Palette.of(context);
    return Panel(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('History', style: type(19, p.text, 700))),
              if (history.isNotEmpty)
                Button(
                  'Clear',
                  tone: Tone.plain,
                  small: true,
                  onTap: app.model.clearHistory,
                ),
            ],
          ),
          if (history.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text(
                'Your transfers will be listed here.',
                style: type(14, p.muted),
              ),
            ),
          for (final r in history.take(50))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: p.soft,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      !r.ok
                          ? Icons.close_rounded
                          : r.sending
                          ? Icons.arrow_upward_rounded
                          : Icons.arrow_downward_rounded,
                      size: 18,
                      color: r.ok ? p.accent : bad,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.what,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type(14, p.text, 600),
                        ),
                        Text(
                          '${r.sending ? 'To' : 'From'} ${r.peer} · '
                          '${day(r.when)} ${r.when.hour.toString().padLeft(2, '0')}:'
                          '${r.when.minute.toString().padLeft(2, '0')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type(12, p.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(size(r.bytes), style: type(13, p.text, 600)),
                      Text(
                        !r.ok
                            ? 'Stopped'
                            : r.average == 0
                            ? 'Done'
                            : speed(r.average),
                        style: type(12, p.muted),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
