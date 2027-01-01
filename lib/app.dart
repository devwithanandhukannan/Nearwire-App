// What every page needs: the model, the settings and the device.

import 'dart:io';

import 'package:flutter/foundation.dart';

import 'library.dart';
import 'model.dart';
import 'motion.dart';
import 'settings.dart';

/// The parts that differ between systems, and that tests stand in for.
abstract class Services {
  bool get desktop;

  /// Whether this device can read a QR code with a camera.
  bool get canScan;

  Future<List<String>> pickFiles();

  /// Desktop only: any folder.
  Future<String?> pickFolder();

  /// Places to save that this system lets the app write to. Empty when any
  /// folder can be chosen.
  Future<Map<String, String>> saveChoices();
  Future<String> defaultSaveFolder();

  Future<void> open(String path);
  Future<void> requestNotifications();
  Future<void> alert(String title, String body, {required bool vibrate});
  Future<void> vibrate();

  /// Stay reachable while the app is not on screen.
  Future<void> setBackground(bool on);

  /// Keep the device awake while bytes are moving.
  Future<void> setBusy(bool on);

  Future<List<Entry>> list(String root) => scan(root);
}

class App extends ChangeNotifier {
  App(this.model, this.services, this.store)
    : settings = store?.loadSettings() ?? Settings() {
    model.history.addAll(store?.loadHistory() ?? const []);
    model.onHistory = () => store?.saveHistory(model.history);
    model.onNotice = say;
  }

  final Model model;
  final Services services;
  final Store? store;
  final Settings settings;
  final banner = ValueNotifier<Notice?>(null);

  /// Room to leave under a page so the floating card hides nothing.
  double get dockSpace => model.transfer != null
      ? 340
      : model.reaching
      ? 130
      : 40;

  void say(String message) => banner.value = Notice(message);

  void change(void Function(Settings) edit) {
    edit(settings);
    store?.saveSettings(settings);
    notifyListeners();
  }

  /// Changes what others see, and remembers it.
  bool setProfile(String name, int? avatar) {
    if (!model.setProfile(name, avatar)) return false;
    change(
      (s) => s
        ..name = model.name
        ..avatar = avatar,
    );
    return true;
  }

  Future<void> useFolder(String folder) async {
    try {
      await Directory(folder).create(recursive: true);
      final probe = File('$folder${Platform.pathSeparator}.nearwire-probe');
      probe.writeAsStringSync('');
      probe.deleteSync();
    } on FileSystemException {
      say('NearWire can’t save there. Choose another folder.');
      return;
    }
    change((s) => s.folder = folder);
    model.setFolder(folder);
  }

  Future<void> addFiles() =>
      _pick(() async => model.addPaths(await services.pickFiles()));

  Future<void> addFolder() => _pick(() async {
    final folder = await services.pickFolder();
    if (folder != null) await model.addPaths([folder]);
  });

  Future<void> chooseSaveFolder() => _pick(() async {
    final folder = await services.pickFolder();
    if (folder != null) await useFolder(folder);
  });

  /// A picker that will not open must say so, or the button just looks dead.
  Future<void> _pick(Future<void> Function() pick) async {
    try {
      await pick();
    } on Exception catch (e) {
      debugPrint('picker failed: $e');
      say(
        services.desktop
            ? 'Couldn’t open the file chooser. Drag files onto the window instead.'
            : 'Couldn’t open the file chooser.',
      );
    }
  }

  /// One tap on a device: choose files if none are chosen, then send.
  Future<void> sendTo(Device device) async {
    if (model.busy || model.reaching || model.question != null) return;
    if (model.picked.isEmpty) await addFiles();
    model.sendTo(device);
  }
}
