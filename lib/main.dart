import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'engine.dart' as engine;
import 'model.dart';
import 'motion.dart';
import 'profile.dart';
import 'screen.dart';
import 'theme.dart';

void main() => runApp(const NearwireApp());

const _android = MethodChannel('nearwire/device');

/// Set with --dart-define=NW_HOUR=21 to preview another time of day.
const _fixedHour = int.fromEnvironment('NW_HOUR', defaultValue: -1);

Palette _now() => Palette.at(_fixedHour < 0 ? DateTime.now().hour : _fixedHour);

Future<Directory> _saveFolder() async {
  if (Platform.isAndroid) {
    // The public Downloads folder, so other apps can open what arrives.
    final public = Directory('/storage/emulated/0/Download/Nearwire');
    try {
      await public.create(recursive: true);
      final probe = File('${public.path}/.probe');
      await probe.writeAsString('');
      await probe.delete();
      return public;
    } on FileSystemException {
      return (await getExternalStorageDirectory())!;
    }
  }
  if (Platform.isIOS) return getApplicationDocumentsDirectory();
  final downloads = await getDownloadsDirectory();
  return Directory('${downloads!.path}${Platform.pathSeparator}Nearwire');
}

class NearwireApp extends StatefulWidget {
  const NearwireApp({super.key});

  @override
  State<NearwireApp> createState() => _NearwireAppState();
}

class _NearwireAppState extends State<NearwireApp> {
  final _banner = ValueNotifier<Notice?>(null);
  late final Model _model = Model(engine.command, onNotice: _notice);
  late final AppLifecycleListener _lifecycle;
  final List<Timer> _timers = [];
  Palette _palette = _now();
  String _home = '';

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

  void _notice(String message) => _banner.value = Notice(message);

  /// Files chosen with "Share > NearWire" in another Android app.
  Future<void> _takeShared() async {
    if (!Platform.isAndroid) return;
    final paths = await _android.invokeListMethod<String>('shared');
    if (paths != null && paths.isNotEmpty) await _model.addPaths(paths);
  }

  Future<void> _start() async {
    try {
      var name = Platform.localHostname.replaceAll('.local', '');
      if (Platform.isAndroid) {
        name = await _android.invokeMethod<String>('start') ?? name;
      }
      final home = await getApplicationSupportDirectory();
      final save = (await _saveFolder()).path;
      if (Platform.isAndroid) {
        _model.onSaved = (path) =>
            _android.invokeMethod<void>('scan', '$save/$path');
      }
      _home = home.path;
      final profile = Profile.load(_home);
      _model.macOS = Platform.isMacOS;
      _model.start(_home, profile.name ?? name, save, profile.avatar);
      _timers.addAll([
        Timer.periodic(const Duration(milliseconds: 100), (_) {
          for (var e = engine.nextEvent(); e != null; e = engine.nextEvent()) {
            _model.handle(e);
          }
        }),
        Timer.periodic(const Duration(seconds: 5), (_) {
          if (!_model.busy) _model.search();
        }),
        Timer.periodic(const Duration(minutes: 1), (_) {
          final next = _now();
          if (next.background != _palette.background) {
            setState(() => _palette = next);
          }
        }),
      ]);
      await _takeShared();
    } catch (e) {
      _notice('Could not start: $e');
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'NearWire',
    debugShowCheckedModeBanner: false,
    scrollBehavior: const MaterialScrollBehavior().copyWith(
      physics: const BouncingScrollPhysics(),
    ),
    theme: ThemeData(
      fontFamily: 'Figtree',
      colorScheme: ColorScheme.fromSeed(
        seedColor: wire,
        brightness: _palette.dark ? Brightness.dark : Brightness.light,
      ),
    ),
    home: AnnotatedRegion<SystemUiOverlayStyle>(
      value:
          (_palette.dark
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark)
              .copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: _palette.sheet,
              ),
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: DropTarget(
                onDragDone: (drop) =>
                    _model.addPaths([for (final f in drop.files) f.path]),
                child: ListenableBuilder(
                  listenable: _model,
                  builder: (context, _) => Screen(
                    _model,
                    _palette,
                    onProfile: (name, avatar) =>
                        Profile(name, avatar).save(_home),
                  ),
                ),
              ),
            ),
            Toast(_banner, dark: _palette.dark),
          ],
        ),
      ),
    ),
  );
}
