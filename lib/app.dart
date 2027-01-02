// What every page needs: the model, the settings, the device, and what the
// bottom bar and the notch are showing.

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show ChangeNotifier, debugPrint;

import 'library.dart';
import 'model.dart';
import 'settings.dart';

/// The parts that differ between systems, and that tests stand in for.
abstract class Services {
  bool get desktop;

  /// Whether this device can read a QR code with a camera.
  bool get canScan;

  bool get canVibrate;

  /// What this device is, before the user says otherwise.
  DeviceKind get kind;

  Future<List<String>> pickFiles(void Function(bool) loading);
  Future<void> clearCopies();

  /// Desktop only: any folder.
  Future<String?> pickFolder();

  /// Places to save that this system lets the app write to. Empty when any
  /// folder can be chosen.
  Future<Map<String, String>> saveChoices();
  Future<String> defaultSaveFolder();

  Future<void> open(String path);

  /// False if the system refused.
  Future<bool> requestNotifications();
  Future<void> alert(String title, String body, {required bool vibrate});

  /// Puts the window in front, for a question someone is waiting on.
  Future<void> comeForward();
  Future<void> vibrate();
  Future<void> chime();

  /// Stay reachable while the app is not on screen.
  Future<void> setBackground(bool on);

  /// Keep the device awake while bytes are moving.
  Future<void> setBusy(bool on);

  Future<List<Entry>> list(String root) => scan(root);
}

enum Section {
  home('Home'),
  files('Files'),
  activity('Activity'),
  settings('Settings');

  const Section(this.label);
  final String label;
}

/// The one job the bottom bar has at a time.
enum BarMode { tabs, to, ready, got }

/// Something the notch says for a few seconds.
class Note {
  const Note(this.title, this.text, {required this.bad});
  final String title, text;
  final bool bad;
}

/// What the user is looking at in Files.
class Filters {
  String query = '';
  Category? category;

  /// 0 for today, otherwise that many days; -1 for [from] and [until].
  int? days;
  DateTime? from, until;
  Order order = Order.newest;

  bool get active =>
      query.trim().isNotEmpty || category != null || days != null;

  (DateTime?, DateTime?) range(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    return switch (days) {
      null => (null, null),
      -1 => (from, until?.add(const Duration(days: 1, milliseconds: -1))),
      0 => (today, null),
      final n => (today.subtract(Duration(days: n - 1)), null),
    };
  }

  void clear() {
    query = '';
    category = null;
    days = null;
    from = until = null;
  }
}

class App extends ChangeNotifier {
  App(this.model, this.services, this.store)
    : settings = store?.loadSettings() ?? Settings() {
    model.history.addAll(store?.loadHistory() ?? const []);
    model.speeds = settings.speeds;
    model.onHistory = () => store?.saveHistory(model.history);
    model.onEvent = _happened;
    model.onSaved = _saved;
    model.addListener(_modelChanged);
  }

  final Model model;
  final Services services;
  final Store? store;
  final Settings settings;

  Section page = Section.home;
  Section previousPage = Section.home;

  /// The tabs are showing even though there is something else to do.
  bool tabs = false;

  /// The fingerprint of the chosen device.
  String? link;

  /// A paired device being picked, for the short "Connecting" moment.
  String? joining;

  /// Looking at the tree while a transfer runs, to send to someone else.
  bool peek = false;

  /// The notch is showing every detail.
  bool expanded = false;

  /// How many files just arrived, while the bar offers to open them.
  int? got;

  /// A finished transfer, while the notch says so.
  ({String title, String text})? finished;
  Note? note;

  /// The folder open in Files, or null for the top.
  String? folder;
  final filters = Filters();

  /// Everything under the save folder.
  List<Entry> files = [];

  /// Paired devices seen this run, so their wire can be drawn as theirs.
  Timer? _gotTimer, _finishedTimer, _noteTimer, _joinTimer;
  int _seenVersion = -1;
  bool _busy = false;
  bool _disposed = false;

  /// The folder the library lives in.
  String get root => settings.folder ?? model.saveTo ?? '';

  DeviceKind get kind => settings.kind ?? services.kind;
  int get avatar => settings.avatar ?? 1;
  int get picture => packPicture(kind, avatar);

  Job? get mainJob => model.jobs.firstOrNull;
  Device? get linked =>
      model.devices.where((d) => d.fingerprint == link).firstOrNull;

  bool get waitingElsewhere => page != Section.home || tabs;

  BarMode get barMode {
    if (waitingElsewhere || (mainJob != null && !peek)) return BarMode.tabs;
    if (got != null) return BarMode.got;
    if (model.picked.isEmpty) return BarMode.tabs;
    final device = linked;
    return device != null && model.jobFor(device.fingerprint) == null
        ? BarMode.ready
        : BarMode.to;
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final t in [_gotTimer, _finishedTimer, _noteTimer, _joinTimer]) {
      t?.cancel();
    }
    model.removeListener(_modelChanged);
    super.dispose();
  }

  void _modelChanged() {
    if (model.libraryVersion != _seenVersion && model.saveTo != null) {
      _seenVersion = model.libraryVersion;
      unawaited(refreshFiles());
    }
    if (model.busy != _busy) {
      _busy = model.busy;
      unawaited(services.setBusy(_busy));
      if (!_busy) {
        peek = false;
        expanded = false;
      }
    }
    // Pairing that finished makes the device the chosen one.
    if (model.reached != null) {
      link = model.reached;
      model.reached = null;
    }
    final connecting = model.connecting;
    if (connecting != null) {
      _pairing = connecting.fingerprint;
    } else if (_pairing != null) {
      if (model.isPaired(_pairing!)) link = _pairing;
      _pairing = null;
    }
    _changed();
  }

  String? _pairing;

  Future<void> refreshFiles() async {
    if (root.isEmpty) return;
    // Only marks made before the listing began can be judged by it: a file
    // that arrives meanwhile would otherwise lose its mark.
    final marked = {...settings.fresh, ...settings.from.keys};
    final list = await services.list(root);
    files = list;
    // Forget marks for files that are gone.
    final paths = {
      for (final e in list)
        if (!e.folder) e.path,
    };
    final gone = {
      for (final p in marked)
        if (p.startsWith(root) && !paths.contains(p)) p,
    };
    settings.fresh.removeWhere(gone.contains);
    settings.from.removeWhere((p, _) => gone.contains(p));
    _changed();
  }

  /// Files that came through NearWire and are still where it put them. Anything
  /// else in the folder is the user's own.
  List<Entry> get received => [
    for (final e in files)
      if (!e.folder &&
          (settings.from.containsKey(e.path) ||
              settings.fresh.contains(e.path)))
        e,
  ];

  /// Sets [entries] aside. Returns how many went, and how to bring them back.
  Future<(int, Future<void> Function())> delete(List<Entry> entries) async {
    final root = this.root;
    final gone = <(Entry, String)>[];
    bool within(String path, Entry e) =>
        path == e.path || path.startsWith('${e.path}${Platform.pathSeparator}');
    // Listing the folder again forgets these, and Undo needs them.
    final fresh = settings.fresh
        .where((p) => entries.any((e) => within(p, e)))
        .toList();
    final from = {
      for (final m in settings.from.entries)
        if (entries.any((e) => within(m.key, e))) m.key: m.value,
    };
    for (final e in entries) {
      try {
        gone.add((e, await trash(e, root)));
      } on FileSystemException catch (error) {
        debugPrint('delete: $error');
      }
    }
    await dropEmpty([for (final (e, _) in gone) e], root);
    if (gone.length < entries.length) {
      say(
        'Some files are still there',
        '${count(entries.length - gone.length)} could not be deleted.',
      );
    }
    await refreshFiles();
    store?.saveSettings(settings);
    return (
      gone.length,
      () async {
        for (final (e, where) in gone) {
          try {
            // Under another name, the marks would be for a different file.
            if (await restore(e, where) != e.path) continue;
          } on FileSystemException catch (error) {
            debugPrint('undo: $error');
            say('Couldn’t bring back ${e.name}');
            continue;
          }
          settings.fresh.addAll(fresh.where((p) => within(p, e)));
          settings.from.addAll({
            for (final m in from.entries)
              if (within(m.key, e)) m.key: m.value,
          });
        }
        await refreshFiles();
        store?.saveSettings(settings);
      },
    );
  }

  bool get _away => away?.call() ?? false;

  /// Whether the app is off screen. Set by the window that owns this.
  bool Function()? away;

  void _happened(Happening h) {
    switch (h) {
      case Asked(:final question):
        if (settings.vibrate) unawaited(services.vibrate());
        if (settings.sound) unawaited(services.chime());
        expanded = false;
        // A banner is gone in seconds, and the other person waits for a yes.
        unawaited(services.comeForward());
        if (_away && settings.notify) {
          final name = model.displayName(question.peer);
          final body = switch (question) {
            Offer(:final count, :final total) =>
              '${_files(count)}, ${size(total)}. Open NearWire to answer.',
            Code() => 'Open NearWire and compare the code.',
          };
          unawaited(
            services.alert(
              question is Offer
                  ? '$name wants to share'
                  : 'Connect with $name?',
              body,
              vibrate: settings.vibrate,
            ),
          );
        }
      case Finished(:final job):
        _finished(job);
      case Told(:final title, :final text, :final bad):
        say(title, text, bad);
    }
    _changed();
  }

  static String _files(int n) => count(n, 'file');

  void _finished(Job job) {
    store?.saveSettings(settings);
    link = job.fingerprint ?? link;
    if (settings.vibrate) unawaited(services.vibrate());
    if (settings.sound) unawaited(services.chime());
    final name = model.displayName(job.peer);
    final title = job.sending
        ? 'Sent to $name'
        : settings.sort
        ? 'Saved to folders by type'
        : 'Saved to ${folderName(root)}';
    final text =
        '${_files(job.count)}, ${size(job.total)} in ${clock(job.meter.seconds)}';
    if (!job.sending) {
      got = job.count;
      _gotTimer?.cancel();
      _gotTimer = Timer(const Duration(seconds: 9), () {
        got = null;
        _changed();
      });
    }
    if (settings.notify) {
      if (_away) {
        unawaited(services.alert(title, text, vibrate: settings.vibrate));
      } else {
        finished = (title: title, text: text);
        _finishedTimer?.cancel();
        _finishedTimer = Timer(const Duration(milliseconds: 3600), () {
          finished = null;
          _changed();
        });
      }
    }
  }

  /// A received file is on disk: mark it new, and sort it if asked to.
  void _saved(String relative) {
    final sender = model.jobs
        .where((j) => !j.sending && j.saved.contains(relative))
        .map((j) => model.displayName(j.peer))
        .firstOrNull;
    unawaited(keep(relative, sender));
  }

  /// Visible for tests.
  Future<void> keep(String relative, String? sender) async {
    var path = join(root, relative.replaceAll('/', Platform.pathSeparator));
    // Only loose files are sorted; folders stay as they were sent.
    if (settings.sort && !relative.contains('/')) {
      final category = categoryOf(path);
      if (category == Category.photos ||
          category == Category.videos ||
          category == Category.audio) {
        try {
          final target = join(root, category.label);
          await Directory(target).create();
          final to = await freeName(target, baseName(path));
          await File(path).rename(to);
          path = to;
        } on FileSystemException {
          // It stays where it arrived.
        }
      }
    }
    settings.fresh.add(path);
    if (sender != null) settings.from[path] = sender;
    store?.saveSettings(settings);
    model.libraryVersion++;
    onSavedFile?.call(path);
    await refreshFiles();
  }

  /// Told of each received file's final path.
  void Function(String path)? onSavedFile;

  void say(String title, [String text = '', bool bad = true]) {
    note = Note(title, text, bad: bad);
    _noteTimer?.cancel();
    _noteTimer = Timer(
      Duration(milliseconds: 2600 + (title.length + text.length) * 30),
      () {
        note = null;
        _changed();
      },
    );
    _changed();
  }

  void dismissNote() {
    _noteTimer?.cancel();
    note = null;
    finished = null;
    _changed();
  }

  void change(void Function(Settings) edit) {
    edit(settings);
    store?.saveSettings(settings);
    _changed();
  }

  /// Changes what others see, and remembers it.
  bool setProfile({String? name, int? avatar, DeviceKind? kind}) {
    final newName = (name ?? model.name ?? '').trim();
    final newAvatar = avatar ?? this.avatar;
    final newKind = kind ?? this.kind;
    if (newName.isEmpty) return false;
    if (!model.setProfile(newName, packPicture(newKind, newAvatar))) {
      return false;
    }
    change(
      (s) => s
        ..name = model.name
        ..avatar = newAvatar
        ..kind = newKind,
    );
    return true;
  }

  void go(Section next) {
    previousPage = page;
    page = next;
    tabs = false;
    if (next == Section.files) got = null;
    _changed();
  }

  /// A tap on a tab: Files starts at the top, with nothing filtered.
  void openTab(Section next) {
    if (next == Section.files) {
      folder = null;
      filters.clear();
    }
    go(next);
  }

  void showCategory(Category category) {
    folder = null;
    filters
      ..clear()
      ..category = category;
    go(Section.files);
  }

  void update() => _changed();

  /// A tap on someone in the tree or the bar.
  Future<void> tap(Device device) async {
    final f = device.fingerprint;
    if (model.jobFor(f) != null) {
      peek = false;
      return _changed();
    }
    if (link == f) {
      // A second tap does the obvious next thing.
      return model.picked.isEmpty ? addFiles() : send();
    }
    _joinTimer?.cancel();
    link = null;
    if (!device.paired) {
      joining = null;
      model.connect(device);
      return _changed();
    }
    joining = f;
    _changed();
    _joinTimer = Timer(const Duration(milliseconds: 500), () {
      joining = null;
      link = f;
      _changed();
    });
  }

  void send() {
    final device = linked;
    if (device == null || model.picked.isEmpty) return;
    if (device.address == null && !device.paired) return;
    model.sendTo(device);
    peek = false;
    tabs = false;
    got = null;
    _changed();
  }

  /// Seconds the chosen files would take to [device], if known.
  double? estimate(Device device) {
    final speed = settings.speeds[device.fingerprint];
    return speed == null || speed <= 0 ? null : model.pickedBytes / speed;
  }

  void showMenu() {
    tabs = true;
    _changed();
  }

  /// Back to what the tabs are hiding.
  void resume() {
    if (mainJob != null) peek = false;
    go(Section.home);
  }

  void togglePeek() {
    peek = !peek;
    if (peek) link = null;
    _changed();
  }

  void changeDevice() {
    link = null;
    _changed();
  }

  void toggleNotch() {
    expanded = !expanded;
    _changed();
  }

  Future<void> useFolder(String path) async {
    try {
      await Directory(path).create(recursive: true);
      final probe = File('$path${Platform.pathSeparator}.nearwire-probe');
      probe.writeAsStringSync('');
      probe.deleteSync();
    } on FileSystemException {
      say('Can’t save there', 'Choose another folder.');
      return;
    }
    folder = null;
    change((s) => s.folder = path);
    model.setFolder(path);
  }

  /// True while the system is still copying the picked files in.
  bool preparing = false;

  void setPreparing(bool on) {
    preparing = on;
    _changed();
  }

  Future<void> addFiles() => _pick(() async {
    // Copies from earlier picks are no longer needed.
    if (model.picked.isEmpty && model.jobs.isEmpty) {
      await services.clearCopies();
    }
    try {
      await _add(await services.pickFiles(setPreparing));
    } finally {
      preparing = false;
      _changed();
    }
  });

  Future<void> addFolder() => _pick(() async {
    final path = await services.pickFolder();
    if (path != null) await _add([path]);
  });

  Future<void> chooseSaveFolder() => _pick(() async {
    final path = await services.pickFolder();
    if (path != null) await useFolder(path);
  });

  /// Files from the picker, a drop or another app.
  Future<void> addPaths(List<String> paths) => _add(paths);

  Future<void> _add(List<String> paths) async {
    if (paths.isEmpty) return;
    await model.addPaths(paths);
    got = null;
    if (model.busy) peek = true;
    go(Section.home);
  }

  bool _picking = false;

  /// One picker at a time: a second one would fail, and would first delete the
  /// copies the first is still making.
  ///
  /// A picker that will not open must say so, or the button just looks dead.
  Future<void> _pick(Future<void> Function() pick) async {
    if (_picking) {
      if (preparing) {
        say('Still getting your files ready', 'Add more in a moment.');
      }
      return;
    }
    _picking = true;
    try {
      await pick();
    } on Exception catch (e) {
      debugPrint('picker failed: $e');
      say(
        'Couldn’t open the chooser',
        services.desktop
            ? 'Drag files onto the window instead.'
            : 'Try sharing to NearWire from another app.',
      );
    } finally {
      _picking = false;
    }
  }

  String folderName(String path) {
    final name = baseName(path);
    return name.isEmpty ? 'NearWire' : name;
  }

  Future<void> openFile(String path) async {
    seen(path);
    await services.open(path);
  }

  void seen(String path) {
    if (settings.fresh.remove(path)) {
      store?.saveSettings(settings);
      _changed();
    }
  }
}
