// Puts the pages, the bar and the notch together.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'bar.dart';
import 'library.dart';
import 'notch.dart';
import 'pages/activity.dart';
import 'pages/files.dart';
import 'pages/home.dart';
import 'pages/page.dart';
import 'pages/settings.dart';
import 'theme.dart';
import 'ui.dart';

class Shell extends StatefulWidget {
  const Shell(this.app, {super.key});
  final App app;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  final _notch = ValueNotifier<double>(0);
  ({String name, Future<void> Function() undo})? _deleted;
  Timer? _undoTimer;

  App get app => widget.app;

  @override
  void initState() {
    super.initState();
    // Anything deleted last time is gone for good now.
    if (app.root.isNotEmpty) unawaited(emptyTrash(app.root));
  }

  @override
  void dispose() {
    _undoTimer?.cancel();
    _notch.dispose();
    super.dispose();
  }

  void _offerUndo(String name, Future<void> Function() undo) {
    _undoTimer?.cancel();
    setState(() => _deleted = (name: name, undo: undo));
    _undoTimer = Timer(const Duration(seconds: 5), () {
      setState(() => _deleted = null);
      unawaited(emptyTrash(app.root));
    });
  }

  Future<void> _undo() async {
    final deleted = _deleted;
    _undoTimer?.cancel();
    setState(() => _deleted = null);
    await deleted?.undo();
  }

  /// Android's back button: out of a folder, then home, then out.
  void _back() {
    if (app.page == Section.files && app.folder != null) {
      app.folder = null;
      app.update();
    } else {
      app.go(Section.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final padding = MediaQuery.paddingOf(context);
    final page = switch (app.page) {
      Section.home => HomePage(app),
      Section.files => FilesPage(app, onDeleted: _offerUndo),
      Section.activity => ActivityPage(app),
      Section.settings => SettingsPage(app),
    };
    // Pages slide in from the side of the tab that was tapped.
    final from = app.page.index.compareTo(app.previousPage.index) * .08;
    final bottom = padding.bottom > 20 ? padding.bottom : 20.0;
    return ValueListenableBuilder(
      valueListenable: _notch,
      builder: (context, notch, child) => AnnotatedRegion(
        value: chrome(p.dark, underNotch: notch > 0),
        child: child!,
      ),
      child: _scope(page, from, bottom, p),
    );
  }

  Widget _scope(Widget page, double from, double bottom, Palette p) {
    return PopScope(
      canPop: app.page == Section.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (app.expanded) app.toggleNotch();
          },
          SingleActivator(
            LogicalKeyboardKey.keyO,
            meta: Theme.of(context).platform == TargetPlatform.macOS,
            control: Theme.of(context).platform != TargetPlatform.macOS,
          ): app.addFiles,
        },
        child: Focus(
          autofocus: true,
          child: Stack(
            children: [
              Positioned.fill(
                child: NotchRoom(
                  notifier: _notch,
                  child: AnimatedSwitcher(
                    duration: motion(context, slow),
                    reverseDuration: Duration.zero,
                    switchInCurve: soft,
                    transitionBuilder: (child, a) => FadeTransition(
                      opacity: a,
                      child: SlideTransition(
                        position: a.drive(
                          Tween(begin: Offset(from, 0), end: Offset.zero),
                        ),
                        child: child,
                      ),
                    ),
                    child: KeyedSubtree(key: ValueKey(app.page), child: page),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Center(child: Notch(app, _notch)),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: bottom + 84 - 10,
                child: Center(
                  child: AnimatedSwitcher(
                    duration: motion(context, gentle),
                    switchInCurve: springy,
                    transitionBuilder: (child, a) =>
                        ScaleTransition(scale: a, child: child),
                    child: _deleted == null
                        ? const SizedBox.shrink()
                        : Semantics(
                            key: ValueKey(_deleted!.name),
                            liveRegion: true,
                            child: Container(
                              padding: const EdgeInsets.only(
                                left: 20,
                                right: 8,
                              ),
                              decoration: BoxDecoration(
                                color: p.ink,
                                borderRadius: BorderRadius.circular(26),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      'Deleted ${_deleted!.name}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: type(14, p.onInk),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Press(
                                    onTap: _undo,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 13,
                                      ),
                                      child: Text(
                                        'Undo',
                                        style: type(14, p.onInk, 700, 0),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                  ),
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: bottom,
                // The keyboard hides the bar, so it never covers a field.
                child: MediaQuery.viewInsetsOf(context).bottom > 0
                    ? const SizedBox.shrink()
                    : Center(child: Dock(app)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
