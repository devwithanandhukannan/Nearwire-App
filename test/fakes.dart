import 'dart:io';

import 'package:nearwire/app.dart';
import 'package:nearwire/library.dart';
import 'package:nearwire/model.dart';
import 'package:nearwire/settings.dart';

/// Records what the app asks of the engine.
class FakeEngine {
  final List<(String, Map<String, dynamic>)> calls = [];
  final List<Map<String, String>> peers = [];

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
      'space' => {'free': 5 << 30},
      'peers' => {'peers': peers},
      _ => <String, dynamic>{},
    };
  }

  List<String> get names => [for (final (c, _) in calls) c];
}

class FakeServices extends Services {
  FakeServices({this.desktop = false});

  @override
  final bool desktop;
  @override
  bool get canScan => !desktop;

  List<String> picks = [];
  bool pickerBroken = false;
  final List<String> alerts = [];
  List<Entry> files = [];

  @override
  Future<List<String>> pickFiles() async {
    if (pickerBroken) throw const FileSystemException('no picker');
    return picks;
  }

  @override
  Future<String?> pickFolder() async => null;
  @override
  Future<Map<String, String>> saveChoices() async =>
      desktop ? {} : {'Downloads': '/s'};
  @override
  Future<String> defaultSaveFolder() async => '/s';
  @override
  Future<void> open(String path) async {}
  @override
  Future<void> requestNotifications() async {}
  @override
  Future<void> alert(
    String title,
    String body, {
    required bool vibrate,
  }) async => alerts.add(title);
  @override
  Future<void> vibrate() async {}
  @override
  Future<void> setBackground(bool on) async {}
  @override
  Future<void> setBusy(bool on) async {}
  @override
  Future<List<Entry>> list(String root) async => files;
}

/// A time that only moves when told to.
class Clock {
  DateTime now = DateTime(2027, 1, 2, 10);
  DateTime call() => now;
  void tick(int milliseconds) =>
      now = now.add(Duration(milliseconds: milliseconds));
}

(App, FakeEngine, FakeServices) fakeApp({bool desktop = false, Clock? clock}) {
  final engine = FakeEngine();
  final services = FakeServices(desktop: desktop);
  final model = Model(engine.call, clock: clock?.call);
  final app = App(model, services, null);
  app.settings.setupDone = true;
  model.start('/h', 'Test phone', '/s');
  return (app, engine, services);
}

const studio = Device('Studio Mac', 'aa', paired: true);

Settings copy(Settings s) => Settings.fromJson(s.toJson());
