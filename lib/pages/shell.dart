// The frame around the pages: a sidebar on wide windows, a bar on phones.

import 'dart:ui';

import 'package:flutter/material.dart';

import '../app.dart';
import '../motion.dart';
import '../theme.dart';
import '../ui.dart';
import 'activity_page.dart';
import 'files_page.dart';
import 'overlays.dart';
import 'send_page.dart';
import 'settings_page.dart';

const _tabs = [
  ('Send', Icons.near_me_outlined, Icons.near_me),
  ('Files', Icons.folder_outlined, Icons.folder),
  ('Activity', Icons.insert_chart_outlined, Icons.insert_chart),
  ('Settings', Icons.settings_outlined, Icons.settings),
];

class Shell extends StatefulWidget {
  const Shell(this.app, {super.key});
  final App app;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  void _go(int tab) => setState(() => _tab = tab);

  Widget _page(bool wide) => switch (_tab) {
    0 => SendPage(widget.app, wide: wide),
    1 => FilesPage(widget.app, wide: wide),
    2 => ActivityPage(widget.app, wide: wide),
    _ => SettingsPage(widget.app, wide: wide),
  };

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([widget.app, widget.app.model]),
      builder: (context, _) => LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 860;
          final page = Swap(
            fill: true,
            rise: 0.015,
            child: KeyedSubtree(key: ValueKey(_tab), child: _page(wide)),
          );
          final main = Stack(
            children: [
              Positioned.fill(child: page),
              Positioned(
                left: 16,
                right: 16,
                bottom: 12,
                child: Align(
                  alignment: wide
                      ? Alignment.bottomRight
                      : Alignment.bottomCenter,
                  child: TransferDock(widget.app),
                ),
              ),
            ],
          );
          return ColoredBox(
            color: p.background,
            child: Stack(
              children: [
                Positioned.fill(
                  child: wide
                      ? Row(
                          children: [
                            _sidebar(p),
                            Expanded(child: SafeArea(child: main)),
                          ],
                        )
                      : Column(
                          children: [
                            Expanded(
                              child: SafeArea(bottom: false, child: main),
                            ),
                            _bar(p),
                          ],
                        ),
                ),
                RequestLayer(widget.app),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _sidebar(Palette p) {
    final model = widget.app.model;
    return Container(
      width: 232,
      decoration: BoxDecoration(
        color: p.sidebar,
        border: Border(right: BorderSide(color: p.line)),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 14, 8, 22),
                child: Row(
                  children: [
                    const Logo(size: 30),
                    const SizedBox(width: 10),
                    Text('NearWire', style: type(18, p.text, 700)),
                  ],
                ),
              ),
              for (var i = 0; i < _tabs.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Press(
                    onTap: () => _go(i),
                    scale: 0.97,
                    child: AnimatedContainer(
                      duration: quick,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: _tab == i ? p.surface : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _tab == i ? _tabs[i].$3 : _tabs[i].$2,
                            size: 19,
                            color: _tab == i ? p.accent : p.muted,
                          ),
                          const SizedBox(width: 11),
                          Text(
                            _tabs[i].$1,
                            style: type(14, p.text, _tab == i ? 600 : 500),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              const Spacer(),
              Press(
                onTap: () => _go(3),
                scale: 0.97,
                child: Panel(
                  padding: const EdgeInsets.all(10),
                  radius: 16,
                  child: Row(
                    children: [
                      Avatar(model.avatar, name: model.name, size: 36),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              model.name ?? 'Starting…',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: type(13, p.text, 600),
                            ),
                            Row(
                              children: [
                                Icon(
                                  Icons.circle,
                                  size: 7,
                                  color: model.address == null ? bad : good,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  model.address == null
                                      ? 'Not visible'
                                      : 'Visible nearby',
                                  style: type(12, p.muted),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Frosted, as on a phone.
  Widget _bar(Palette p) => ClipRect(
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.surface.withValues(alpha: 0.92),
          border: Border(top: BorderSide(color: p.line)),
        ),
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              for (var i = 0; i < _tabs.length; i++)
                Expanded(
                  child: Press(
                    onTap: () => _go(i),
                    scale: 0.9,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Column(
                        children: [
                          Icon(
                            _tab == i ? _tabs[i].$3 : _tabs[i].$2,
                            size: 23,
                            color: _tab == i ? p.accent : p.muted,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _tabs[i].$1,
                            style: type(
                              11,
                              _tab == i ? p.accent : p.muted,
                              600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
