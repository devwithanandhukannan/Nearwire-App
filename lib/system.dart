// The real device behind [Services].

import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'dart:ui' show PlatformDispatcher;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'model.dart';
import 'settings.dart' show DeviceKind;

const device = MethodChannel('nearwire/device');

class System extends Services {
  final _notes = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  int _next = 0;

  @override
  bool get desktop =>
      Platform.isMacOS || Platform.isWindows || Platform.isLinux;

  @override
  bool get canScan => Platform.isAndroid || Platform.isIOS;

  Future<void> start() async {
    try {
      const apple = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      await _notes.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_wire'),
          iOS: apple,
          macOS: apple,
          linux: LinuxInitializationSettings(defaultActionName: 'Open'),
          windows: WindowsInitializationSettings(
            appName: 'NearWire',
            appUserModelId: 'io.github.devwithanandhukannan.nearwire',
            guid: '7c0b6c1e-4a1e-4a55-9a57-3f1f5c0f9b21',
          ),
        ),
      );
      _ready = true;
    } catch (_) {
      // A desktop with no notification service still works without them.
    }
  }

  /// False only if the system said no.
  @override
  Future<bool> requestNotifications() async {
    try {
      final android = await _notes
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
      final ios = await _notes
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, sound: true);
      final mac = await _notes
          .resolvePlatformSpecificImplementation<
            MacOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, sound: true);
      return (android ?? ios ?? mac) != false;
    } catch (_) {
      return true;
    }
  }

  @override
  DeviceKind get kind {
    if (Platform.isMacOS) return DeviceKind.mac;
    if (Platform.isWindows) return DeviceKind.windows;
    if (Platform.isLinux) return DeviceKind.linux;
    final view = PlatformDispatcher.instance.views.first;
    final tablet =
        view.physicalSize.shortestSide / view.devicePixelRatio >= 600;
    if (Platform.isIOS) return tablet ? DeviceKind.ipad : DeviceKind.iphone;
    return tablet ? DeviceKind.tablet : DeviceKind.android;
  }

  @override
  bool get canVibrate => Platform.isAndroid || Platform.isIOS;

  File? _chime;

  /// A short, soft tone: two notes.
  @override
  Future<void> chime() async {
    try {
      var file = _chime;
      if (file == null) {
        final folder = await getTemporaryDirectory();
        file = _chime = File(
          '${folder.path}${Platform.pathSeparator}nearwire-chime.wav',
        );
        await file.writeAsBytes(chimeWav());
      }
      if (Platform.isAndroid || Platform.isIOS) {
        await device.invokeMethod<void>('sound', file.path);
      } else if (Platform.isMacOS) {
        await Process.run('afplay', [file.path]);
      } else if (Platform.isWindows) {
        await Process.run(
          'powershell',
          [
            '-NoProfile',
            '-Command',
            r'(New-Object Media.SoundPlayer $env:NEARWIRE_CHIME).PlaySync()',
          ],
          environment: {'NEARWIRE_CHIME': file.path},
        );
      } else if (Platform.isLinux) {
        await Process.run('paplay', [file.path]);
      }
    } catch (_) {
      // Silence is better than an error about a sound.
    }
  }

  @override
  Future<void> comeForward() async {
    if (!Platform.isMacOS) return;
    try {
      await const MethodChannel(
        'nearwire/window',
      ).invokeMethod<void>('forward');
    } on PlatformException catch (e) {
      debugPrint('window: $e');
    }
  }

  @override
  Future<void> alert(String title, String body, {required bool vibrate}) async {
    if (!_ready) return;
    try {
      await _notes.show(
        id: _next++ % 20,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            // Android fixes vibration per channel, so there is one of each.
            vibrate ? 'transfers' : 'transfers_quiet',
            vibrate ? 'Requests and transfers' : 'Transfers without vibration',
            importance: Importance.high,
            priority: Priority.high,
            enableVibration: vibrate,
          ),
        ),
      );
    } catch (_) {}
  }

  @override
  Future<void> vibrate() async {
    if (Platform.isAndroid) {
      await device.invokeMethod<void>('buzz');
    } else {
      await HapticFeedback.heavyImpact();
    }
  }

  @override
  Future<void> setBackground(bool on) async {
    if (Platform.isAndroid) {
      await device.invokeMethod<void>('background', on);
    }
  }

  @override
  Future<void> setBusy(bool on) async {
    if (Platform.isAndroid) await device.invokeMethod<void>('busy', on);
  }

  @override
  Future<List<String>> pickFiles(void Function(bool) loading) async {
    if (Platform.isAndroid) {
      return readable(await device.invokeListMethod<Map>('pick'), loading);
    }
    final files = await FilePicker.pickFiles(
      onFileLoading: (status) => loading(status == FilePickerStatus.picking),
    );
    return [for (final f in files) ?f.path];
  }

  /// Paths the model takes, from what Android handed over: open files as they
  /// are, and the rest (such as files still in the cloud) copied in.
  Future<List<String>> readable(
    List<Map>? items,
    void Function(bool) loading,
  ) async {
    final paths = <String>[];
    final far = <String>[];
    for (final item in items ?? const <Map>[]) {
      final fd = item['fd'];
      fd == null
          ? far.add(item['uri'] as String)
          : paths.add('$openFile$fd/${item['name']}');
    }
    if (far.isNotEmpty) {
      loading(true);
      try {
        final copies = await device.invokeListMethod<String>('copy', far);
        paths.addAll(copies ?? const []);
      } finally {
        loading(false);
      }
    }
    return paths;
  }

  /// Deletes the copies that phones make of picked files.
  @override
  Future<void> clearCopies() async {
    if (desktop) return;
    try {
      await FilePicker.clearTemporaryFiles();
    } on Exception catch (e) {
      debugPrint('could not clear copies: $e');
    }
  }

  @override
  Future<String?> pickFolder() async =>
      (await FilePicker.pickDirectory())?.toFilePath();

  @override
  Future<Map<String, String>> saveChoices() async {
    if (Platform.isAndroid) {
      // The public folders an app may write to without asking for access to
      // everything on the phone.
      const root = '/storage/emulated/0';
      return {
        'Downloads': '$root/Download/Nearwire',
        'Documents': '$root/Documents/NearWire',
        'Only in this app':
            '${(await getExternalStorageDirectory())!.path}/Received',
      };
    }
    if (Platform.isIOS) {
      final documents = (await getApplicationDocumentsDirectory()).path;
      return {'NearWire': documents, 'Received': '$documents/Received'};
    }
    return const {};
  }

  @override
  Future<String> defaultSaveFolder() async {
    if (Platform.isAndroid) {
      final choices = await saveChoices();
      try {
        final folder = Directory(choices['Downloads']!);
        await folder.create(recursive: true);
        return folder.path;
      } on FileSystemException {
        return choices['Only in this app']!;
      }
    }
    if (Platform.isIOS) {
      return (await getApplicationDocumentsDirectory()).path;
    }
    final downloads = await getDownloadsDirectory();
    return '${downloads!.path}${Platform.pathSeparator}Nearwire';
  }

  @override
  Future<void> open(String path) async {
    if (Platform.isAndroid) {
      await device.invokeMethod<void>('open', path);
    } else if (Platform.isMacOS) {
      await Process.run('open', [path]);
    } else if (Platform.isWindows) {
      await Process.run('explorer', [path]);
    } else if (Platform.isLinux) {
      await Process.run('xdg-open', [path]);
    }
  }
}

/// The chime as a WAV file: 880 then 1175 Hz, each fading out.
Uint8List chimeWav() {
  const rate = 22050;
  final samples = (rate * .68).round();
  final data = ByteData(44 + samples * 2);
  void text(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  text(0, 'RIFF');
  data.setUint32(4, 36 + samples * 2, Endian.little);
  text(8, 'WAVEfmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, rate, Endian.little);
  data.setUint32(28, rate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  text(36, 'data');
  data.setUint32(40, samples * 2, Endian.little);
  for (var i = 0; i < samples; i++) {
    final t = i / rate;
    var v = 0.0;
    for (final (at, hz) in const [(0.0, 880.0), (0.13, 1175.0)]) {
      final u = t - at;
      if (u < 0) continue;
      final level = u < .02 ? u / .02 : exp(-(u - .02) * 9);
      v += sin(2 * pi * hz * u) * level * .18;
    }
    data.setInt16(44 + i * 2, (v.clamp(-1, 1) * 32767).round(), Endian.little);
  }
  return data.buffer.asUint8List();
}
