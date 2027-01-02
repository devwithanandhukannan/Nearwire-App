// Activity: what was sent and received, by day.

import 'package:flutter/material.dart' hide Card;

import '../app.dart';
import '../file_icon.dart';
import '../icons.dart';
import '../model.dart';
import '../settings.dart';
import '../theme.dart';
import '../ui.dart';
import 'page.dart';
import 'sheets.dart';

class ActivityPage extends StatefulWidget {
  const ActivityPage(this.app, {super.key});
  final App app;

  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  /// Null for all, true for sent, false for received.
  bool? _sent;

  Future<void> _clear() async {
    final yes = await askDelete(
      context,
      'Clear activity?',
      'The list and the fastest speed start over. Your files stay.',
    );
    if (yes) widget.app.model.clearHistory();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final app = widget.app;
    final list = [
      for (final r in app.model.history)
        if (_sent == null || r.sending == _sent) r,
    ];
    final days = <String, List<Record>>{};
    for (final r in list) {
      (days[day(r.when)] ??= []).add(r);
    }
    return PageFrame(
      children: [
        TopBar(
          'Activity',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: p.fill,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final (value, label) in const [
                      (null, 'All'),
                      (true, 'Sent'),
                      (false, 'Received'),
                    ])
                      Press(
                        selected: _sent == value,
                        onTap: () => setState(() => _sent = value),
                        child: AnimatedContainer(
                          duration: motion(context, quick),
                          constraints: const BoxConstraints(minHeight: 38),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: _sent == value
                                ? (p.dark
                                      ? const Color(0xFF55555B)
                                      : Colors.white)
                                : p.fill.withValues(alpha: 0),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Center(
                            widthFactor: 1,
                            child: Text(label, style: type(13, p.ink, 600)),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (app.model.history.isNotEmpty) ...[
                const SizedBox(width: 8),
                Round(Glyph.trash, label: 'Clear activity', onTap: _clear),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (list.isEmpty)
          const Empty(
            'Nothing here yet',
            'Transfers show up as soon as they finish.',
          ),
        for (final entry in days.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
            child: Text(entry.key, style: type(13, p.sub, 600)),
          ),
          Card(
            child: Column(
              children: [for (final r in entry.value) _Item(app, r)],
            ),
          ),
        ],
      ],
    );
  }
}

class _Item extends StatelessWidget {
  const _Item(this.app, this.record);
  final App app;
  final Record record;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final r = record;
    final bits = app.settings.bits;
    return MergeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 58),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              FileIcon(r.first, width: 31),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: type(14, p.ink, 600),
                    ),
                    Text(
                      '${!r.ok
                          ? 'Not finished, '
                          : r.sending
                          ? 'Sent to '
                          : 'Received from '}${r.peer}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type(12, p.sub),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(size(r.bytes), style: figures(type(13, p.ink, 600))),
                  Text(
                    r.ok && r.average > 0
                        ? '${clock(r.seconds)}, ${rate(r.average, bits: bits)} ${unit(bits: bits)}'
                        : time(r.when),
                    style: figures(type(12, p.sub)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
