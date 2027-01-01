// What the user chose, and what has been transferred. Kept on this device.

import 'dart:convert';
import 'dart:io';

/// Built-in avatars. Only the position in this list is sent to other devices,
/// so add new ones at the end.
const avatars = [
  '🦊', '🐼', '🐯', '🦁', '🐨', '🐸', '🐵', '🦉', //
  '🐙', '🦄', '🐳', '🦋', '🌻', '🍉', '🚀', '⚡',
];

String? avatarFor(int? index) =>
    index == null || index < 0 || index >= avatars.length
    ? null
    : avatars[index];

enum Appearance { system, light, dark }

class Settings {
  String? name;
  int? avatar;
  String? folder;
  Appearance appearance = Appearance.system;
  bool notify = true;
  bool vibrate = true;
  bool background = true;
  bool setupDone = false;

  Map<String, dynamic> toJson() => {
    'name': name,
    'avatar': avatar,
    'folder': folder,
    'appearance': appearance.name,
    'notify': notify,
    'vibrate': vibrate,
    'background': background,
    'setupDone': setupDone,
  };

  static Settings fromJson(Map<String, dynamic> json) => Settings()
    ..name = json['name'] as String?
    ..avatar = json['avatar'] as int?
    ..folder = json['folder'] as String?
    ..appearance =
        Appearance.values.asNameMap()[json['appearance']] ?? Appearance.system
    ..notify = json['notify'] as bool? ?? true
    ..vibrate = json['vibrate'] as bool? ?? true
    ..background = json['background'] as bool? ?? true
    ..setupDone = json['setupDone'] as bool? ?? false;
}

/// One finished, failed or cancelled transfer.
class Record {
  const Record({
    required this.sending,
    required this.peer,
    required this.what,
    required this.bytes,
    required this.when,
    required this.ok,
    this.seconds = 0,
    this.average = 0,
    this.peak = 0,
  });

  final bool sending, ok;
  final String peer, what;
  final int bytes;
  final DateTime when;
  final double seconds, average, peak;

  Map<String, dynamic> toJson() => {
    'sending': sending,
    'peer': peer,
    'what': what,
    'bytes': bytes,
    'when': when.millisecondsSinceEpoch,
    'ok': ok,
    'seconds': seconds,
    'average': average,
    'peak': peak,
  };

  static Record fromJson(Map<String, dynamic> j) => Record(
    sending: j['sending'] as bool,
    peer: j['peer'] as String,
    what: j['what'] as String,
    bytes: j['bytes'] as int,
    when: DateTime.fromMillisecondsSinceEpoch(j['when'] as int),
    ok: j['ok'] as bool,
    seconds: (j['seconds'] as num).toDouble(),
    average: (j['average'] as num).toDouble(),
    peak: (j['peak'] as num).toDouble(),
  );
}

/// Reads and writes both, as small JSON files in the app's own folder.
class Store {
  Store(this.home);
  final String home;

  File _file(String name) => File('$home${Platform.pathSeparator}$name');

  dynamic _read(String name) {
    try {
      return jsonDecode(_file(name).readAsStringSync());
    } catch (_) {
      return null;
    }
  }

  void _write(String name, Object value) {
    Directory(home).createSync(recursive: true);
    _file(name).writeAsStringSync(jsonEncode(value));
  }

  Settings loadSettings() {
    // profile.json is where earlier builds kept the name and picture.
    final json = _read('settings.json') ?? _read('profile.json');
    return json is Map<String, dynamic> ? Settings.fromJson(json) : Settings();
  }

  void saveSettings(Settings s) => _write('settings.json', s.toJson());

  List<Record> loadHistory() {
    try {
      return [
        for (final j in _read('history.json') as List)
          Record.fromJson(j as Map<String, dynamic>),
      ];
    } catch (_) {
      return [];
    }
  }

  void saveHistory(List<Record> records) =>
      _write('history.json', [for (final r in records) r.toJson()]);
}
