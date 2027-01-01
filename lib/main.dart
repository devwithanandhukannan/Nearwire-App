import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'engine.dart' as engine;
import 'model.dart';
import 'motion.dart';
import 'pages/setup_page.dart';
import 'pages/shell.dart';
import 'settings.dart';
import 'system.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
  bool _busy = false;

  App get app => widget.app;
  Model get model => app.model;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _takeShared);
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
    final paths = await device.invokeListMethod<String>('shared');
    if (paths != null && paths.isNotEmpty) await model.addPaths(paths);
  }

  void _alert(Alert kind, String title, String body) {
    final away =
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed;
    // A request needs an answer, so it always buzzes.
    if (kind == Alert.request && app.settings.vibrate) app.services.vibrate();
    if (away && app.settings.notify) {
      app.services.alert(title, body, vibrate: app.settings.vibrate);
    } else if (kind == Alert.done) {
      app.say(title);
    }
  }

  void _watchBusy() {
    if (model.busy != _busy) {
      _busy = model.busy;
      app.services.setBusy(_busy);
    }
  }

  Future<void> _start() async {
    try {
      var name = Platform.localHostname.replaceAll('.local', '');
      if (Platform.isAndroid) {
        name = await device.invokeMethod<String>('start') ?? name;
      }
      final saved = app.settings.folder;
      final folder = saved ?? await app.services.defaultSaveFolder();
      model.onAlert = _alert;
      model.addListener(_watchBusy);
      model.macOS = Platform.isMacOS;
      if (Platform.isAndroid) {
        model.onSaved = (path) =>
            device.invokeMethod<void>('scan', '${model.saveTo}/$path');
      }
      model.start(
        widget.home,
        app.settings.name ?? name,
        folder,
        app.settings.avatar,
      );
      _timers.addAll([
        Timer.periodic(const Duration(milliseconds: 100), (_) {
          for (var e = engine.nextEvent(); e != null; e = engine.nextEvent()) {
            model.handle(e);
          }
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
      app.say('Could not start: $e');
    }
  }

  ThemeData _theme(Palette p) => ThemeData(
    fontFamily: fontFamily,
    brightness: p.dark ? Brightness.dark : Brightness.light,
    scaffoldBackgroundColor: p.background,
    colorScheme: ColorScheme.fromSeed(
      seedColor: p.accent,
      brightness: p.dark ? Brightness.dark : Brightness.light,
    ).copyWith(primary: p.accent, surface: p.surface),
    splashFactory: NoSplash.splashFactory,
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) => MaterialApp(
      title: 'NearWire',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        physics: const BouncingScrollPhysics(),
      ),
      theme: _theme(Palette.light),
      darkTheme: _theme(Palette.night),
      themeMode: switch (app.settings.appearance) {
        Appearance.system => ThemeMode.system,
        Appearance.light => ThemeMode.light,
        Appearance.dark => ThemeMode.dark,
      },
      builder: (context, child) {
        final p = Palette.of(context);
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value:
              (p.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
                  .copyWith(
                    statusBarColor: Colors.transparent,
                    systemNavigationBarColor: p.surface,
                  ),
          child: Stack(children: [child!, Toast(app.banner)]),
        );
      },
      home: Scaffold(
        body: DropTarget(
          onDragDone: (drop) =>
              model.addPaths([for (final f in drop.files) f.path]),
          child: ListenableBuilder(
            listenable: Listenable.merge([app, model]),
            builder: (context, _) => Swap(
              fill: true,
              child: app.settings.setupDone
                  ? Shell(app, key: const ValueKey('shell'))
                  : SetupPage(app, key: const ValueKey('setup')),
            ),
          ),
        ),
      ),
    ),
  );
}
