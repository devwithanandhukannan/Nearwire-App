// The real device behind [Services].

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';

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

  @override
  Future<void> requestNotifications() async {
    try {
      await _notes
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
      await _notes
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, sound: true);
      await _notes
          .resolvePlatformSpecificImplementation<
            MacOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, sound: true);
    } catch (_) {}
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
  Future<List<String>> pickFiles() async {
    final files = await FilePicker.pickFiles();
    return [for (final f in files) ?f.path];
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
