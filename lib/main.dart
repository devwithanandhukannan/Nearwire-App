import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'engine.dart' as engine;
import 'model.dart';
import 'pages/setup.dart';
import 'settings.dart';
import 'shell.dart';
import 'system.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  final home = (await getApplicationSupportDirectory()).path;
  final system = System();
  await system.start();
  runApp(NearwireApp(App(Model(engine.command), system, Store(home)), home));
}

class NearwireApp extends StatefulWidget {
  const NearwireApp(this.app, this.home, {super.key});
  final App app;
  final String home;

  @override
  State<NearwireApp> createState() => _NearwireAppState();
}

class _NearwireAppState extends State<NearwireApp> {
  late final AppLifecycleListener _lifecycle;
  final List<Timer> _timers = [];
  final _clock = Stopwatch()..start();

  App get app => widget.app;
  Model get model => app.model;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        unawaited(_takeShared());
        model.search();
        unawaited(app.refreshFiles());
      },
    );
    _start();
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _lifecycle.dispose();
    super.dispose();
  }

  /// Files chosen with "Share > NearWire" in another Android app.
  Future<void> _takeShared() async {
    if (!Platform.isAndroid) return;
    final items = await device.invokeListMethod<Map>('shared');
    final services = app.services;
    if (services is! System || items == null || items.isEmpty) return;
    await app.addPaths(await services.readable(items, app.setPreparing));
  }

  Future<void> _start() async {
    try {
      var name = Platform.localHostname.replaceAll('.local', '');
      if (Platform.isAndroid) {
        name = await device.invokeMethod<String>('start') ?? name;
      }
      final folder =
          app.settings.folder ?? await app.services.defaultSaveFolder();
      // Remembered, so the library knows its root before anything else.
      app.settings.folder = folder;
      app.away = () =>
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed;
      model.macOS = Platform.isMacOS;
      if (Platform.isAndroid) {
        // Without this, other apps do not list a newly saved file.
        app.onSavedFile = (path) => device.invokeMethod<void>('scan', path);
      }
      model.start(widget.home, app.settings.name ?? name, folder, app.picture);
      var last = _clock.elapsedMilliseconds;
      _timers.addAll([
        Timer.periodic(const Duration(milliseconds: 100), (_) {
          for (var e = engine.nextEvent(); e != null; e = engine.nextEvent()) {
            model.handle(e);
          }
          final now = _clock.elapsedMilliseconds;
          // A stall of the app itself is not a stall of the network.
          model.tick(((now - last) / 1000).clamp(0, 2));
          last = now;
        }),
        Timer.periodic(const Duration(seconds: 5), (_) {
          if (!model.busy) model.search();
        }),
      ]);
      if (app.settings.setupDone) {
        await app.services.setBackground(app.settings.background);
      }
      await _takeShared();
    } catch (e) {
      app.say('Couldn’t start', 'Close NearWire and open it again. $e');
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'NearWire',
    debugShowCheckedModeBanner: false,
    scrollBehavior: const MaterialScrollBehavior().copyWith(
      physics: const BouncingScrollPhysics(),
      scrollbars: false,
    ),
    theme: themeFor(Palette.light),
    darkTheme: themeFor(Palette.night),
    home: Root(app),
  );
}

/// Setup the first time, then the app.
class Root extends StatelessWidget {
  const Root(this.app, {super.key});
  final App app;

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    value: chrome(Palette.of(context).dark),
    child: Scaffold(
      resizeToAvoidBottomInset: false,
      body: DropZone(
        app,
        child: ListenableBuilder(
          listenable: app,
          builder: (context, _) => AnimatedSwitcher(
            duration: motion(context, slow),
            child: app.settings.setupDone
                ? Shell(app, key: const ValueKey('shell'))
                : SetupPage(app, key: const ValueKey('setup')),
          ),
        ),
      ),
    ),
  );
}

/// Takes files dropped on the window, and shows that it will while they are
/// held over it.
class DropZone extends StatefulWidget {
  const DropZone(this.app, {super.key, required this.child});
  final App app;
  final Widget child;

  @override
  State<DropZone> createState() => _DropZoneState();
}

class _DropZoneState extends State<DropZone> {
  bool _over = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return DropTarget(
      onDragEntered: (_) => setState(() => _over = true),
      onDragExited: (_) => setState(() => _over = false),
      onDragDone: (drop) {
        setState(() => _over = false);
        widget.app.addPaths([for (final f in drop.files) f.path]);
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          IgnorePointer(
            child: AnimatedOpacity(
              opacity: _over ? 1 : 0,
              duration: motion(context, quick),
              child: ExcludeSemantics(
                excluding: !_over,
                child: Container(
                  margin: const EdgeInsets.all(16),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: p.background.withValues(alpha: .93),
                    borderRadius: BorderRadius.circular(32),
                    border: Border.all(color: blue, width: 3),
                  ),
                  child: Text('Drop to send', style: type(28, p.ink, 700)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
