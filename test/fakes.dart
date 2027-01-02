import 'dart:async';
import 'dart:io';

import 'package:nearwire/app.dart';
import 'package:nearwire/library.dart';
import 'package:nearwire/model.dart';
import 'package:nearwire/settings.dart';

/// Records what the app asks of the engine.
class FakeEngine {
  final List<(String, Map<String, dynamic>)> calls = [];
  final List<Map<String, String>> peers = [];
  int _job = 0;
  int free = 5000000000, total = 10000000000;

  Map<String, dynamic> call(
    String cmd, [
    Map<String, dynamic> args = const {},
  ]) {
    calls.add((cmd, args));
    return switch (cmd) {
      'start' => {'name': 'Test phone'},
      'profile' => {'name': args['name']},
      'receive' => {'address': '10.0.0.2:47100'},
      'ticket' => {'ticket': 'nearwire://pair?test'},
      'space' => {'free': free, 'total': total},
      'peers' => {'peers': peers},
      'send' => {'job': ++_job},
      'hold' => {'path': 'held:${args['fd']}/${args['name']}', 'bytes': 500},
      _ => <String, dynamic>{},
    };
  }

  List<String> get names => [for (final (c, _) in calls) c];
  Map<String, dynamic> last(String cmd) =>
      calls.lastWhere((c) => c.$1 == cmd).$2;
}

class FakeServices extends Services {
  FakeServices({this.desktop = false});

  @override
  final bool desktop;
  @override
  bool get canScan => !desktop;
  @override
  bool get canVibrate => !desktop;
  @override
  DeviceKind get kind => desktop ? DeviceKind.mac : DeviceKind.android;

  List<String> picks = [];
  bool pickerBroken = false;
  Completer<void>? pickGate;
  int picksOpened = 0;
  int cleared = 0;
  bool notificationsAllowed = true;
  final List<String> alerts = [];
  final List<String> opened = [];
  int buzzes = 0, chimes = 0, forward = 0;
  List<Entry> files = [];

  @override
  Future<List<String>> pickFiles(void Function(bool) loading) async {
    if (pickerBroken) throw const FileSystemException('no picker');
    picksOpened++;
    await pickGate?.future;
    return picks;
  }

  @override
  Future<void> clearCopies() async => cleared++;
  @override
  Future<String?> pickFolder() async => null;
  @override
  Future<Map<String, String>> saveChoices() async =>
      desktop ? {} : {'Downloads': '/s', 'Documents': '/d'};
  @override
  Future<String> defaultSaveFolder() async => '/s';
  @override
  Future<void> open(String path) async => opened.add(path);
  @override
  Future<bool> requestNotifications() async => notificationsAllowed;
  @override
  Future<void> alert(
    String title,
    String body, {
    required bool vibrate,
  }) async => alerts.add(title);
  @override
  Future<void> comeForward() async => forward++;
  @override
  Future<void> vibrate() async => buzzes++;
  @override
  Future<void> chime() async => chimes++;
  @override
  Future<void> setBackground(bool on) async {}
  @override
  Future<void> setBusy(bool on) async {}
  @override
  Future<List<Entry>> list(String root) async => disk ? scan(root) : files;

  /// Whether to list what is really on disk.
  bool disk = false;
}

/// A time that only moves when told to.
class Clock {
  DateTime now = DateTime(2027, 1, 2, 10);
  DateTime call() => now;
}

(App, FakeEngine, FakeServices) fakeApp({bool desktop = false, Clock? clock}) {
  final engine = FakeEngine();
  final services = FakeServices(desktop: desktop);
  final model = Model(engine.call, clock: clock?.call);
  final app = App(model, services, null);
  app.settings
    ..setupDone = true
    ..folder = '/s';
  model.start('/h', 'Test phone', '/s', app.picture);
  return (app, engine, services);
}

Map<String, dynamic> found(List<(String, String, int?)> devices) => {
  'type': 'found',
  'devices': [
    for (final (name, fingerprint, picture) in devices)
      {
        'name': name,
        'fingerprint': fingerprint,
        'address': '10.0.0.3:47100',
        'avatar': picture,
      },
  ],
};

Map<String, dynamic> offer(
  int id, {
  String peer = 'Studio Mac',
  int total = 4000000,
  List<String> files = const ['a.jpg'],
}) => {
  'type': 'approve',
  'id': id,
  'peer': peer,
  'files': [
    for (final f in files) {'path': f, 'size': total ~/ files.length},
  ],
  'count': files.length,
  'total': total,
};
