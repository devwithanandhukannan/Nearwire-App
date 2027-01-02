// What the user chose, and what has been transferred. Kept on this device.

import 'dart:convert';
import 'dart:io';

/// Built-in icons. Only the position in this list is sent to other devices,
/// so add new ones at the end.
const avatars = [
  '🦊', '🐼', '🐯', '🦁', '🐨', '🐸', '🐵', '🦉', //
  '🐙', '🦄', '🐳', '🦋', '🌻', '🍉', '🚀', '⚡',
];

const avatarNames = [
  'Fox', 'Panda', 'Tiger', 'Lion', 'Koala', 'Frog', 'Monkey', 'Owl', //
  'Octopus', 'Unicorn', 'Whale', 'Butterfly', 'Sunflower', 'Watermelon',
  'Rocket', 'Lightning',
];

String? avatarFor(int? index) =>
    index == null || index < 0 || index >= avatars.length
    ? null
    : avatars[index];

/// The device types of the design. Sent to others by position, so add new ones
/// at the end.
enum DeviceKind {
  mac('Mac'),
  windows('Windows'),
  linux('Linux'),
  laptop('Laptop'),
  iphone('iPhone'),
  android('Android'),
  ipad('iPad'),
  tablet('Tablet');

  const DeviceKind(this.label);
  final String label;

  /// How the type is described under someone else's name.
  String get long => switch (this) {
    mac => 'Mac',
    windows => 'Windows PC',
    linux => 'Linux PC',
    laptop => 'Laptop',
    iphone => 'iPhone',
    android => 'Android phone',
    ipad => 'iPad',
    tablet => 'Tablet',
  };
}

/// The one small number a device announces: its type and its icon together.
int packPicture(DeviceKind kind, int avatar) => (kind.index + 1) * 16 + avatar;

/// Either half can be missing: the command-line tool announces neither, and an
/// earlier app announced only the icon.
({DeviceKind? kind, int? avatar}) unpackPicture(int? picture) {
  if (picture == null || picture < 0) return (kind: null, avatar: null);
  final kind = picture ~/ 16 - 1;
  return (
    kind: kind >= 0 && kind < DeviceKind.values.length
        ? DeviceKind.values[kind]
        : null,
    avatar: picture % 16,
  );
}

class Settings {
  String? name;
  int? avatar;
  DeviceKind? kind;
  String? folder;
  bool sort = false;
  bool notify = true;
  bool vibrate = true;
  bool sound = false;
  bool bits = false;
  bool background = true;
  bool setupDone = false;

  /// Bytes per second last time, by device fingerprint.
  final Map<String, double> speeds = {};

  /// Files received and not yet opened.
  final Set<String> fresh = {};

  /// Who sent each received file.
  final Map<String, String> from = {};

  Map<String, dynamic> toJson() => {
    'name': name,
    'avatar': avatar,
    'kind': kind?.name,
    'folder': folder,
    'sort': sort,
    'notify': notify,
    'vibrate': vibrate,
    'sound': sound,
    'bits': bits,
    'background': background,
    'setupDone': setupDone,
    'speeds': speeds,
    'fresh': [...fresh],
    'from': from,
  };

  static Settings fromJson(Map<String, dynamic> json) {
    final s = Settings()
      ..name = json['name'] as String?
      ..avatar = json['avatar'] as int?
      ..kind = DeviceKind.values.asNameMap()[json['kind']]
      ..folder = json['folder'] as String?
      ..sort = json['sort'] as bool? ?? false
      ..notify = json['notify'] as bool? ?? true
      ..vibrate = json['vibrate'] as bool? ?? true
      ..sound = json['sound'] as bool? ?? false
      ..bits = json['bits'] as bool? ?? false
      ..background = json['background'] as bool? ?? true
      ..setupDone = json['setupDone'] as bool? ?? false;
    for (final e in (json['speeds'] as Map? ?? {}).entries) {
      s.speeds[e.key as String] = (e.value as num).toDouble();
    }
    s.fresh.addAll([...json['fresh'] as List? ?? []].cast<String>());
    s.from.addAll((json['from'] as Map? ?? {}).cast<String, String>());
    return s;
  }
}

/// One finished, failed or cancelled transfer.
class Record {
  const Record({
    required this.sending,
    required this.peer,
    required this.names,
    required this.count,
    required this.bytes,
    required this.when,
    required this.ok,
    this.seconds = 0,
    this.average = 0,
    this.peak = 0,
    this.picture,
  });

  final bool sending, ok;
  final String peer;

  /// The first few file names, and how many files there were.
  final List<String> names;
  final int count, bytes;
  final DateTime when;
  final double seconds, average, peak;

  /// The other device's [packPicture].
  final int? picture;

  String get first => names.firstOrNull ?? 'Files';
  String get title => count > 1 ? '$first and ${count - 1} more' : first;

  Map<String, dynamic> toJson() => {
    'sending': sending,
    'peer': peer,
    'names': names,
    'count': count,
    'bytes': bytes,
    'when': when.millisecondsSinceEpoch,
    'ok': ok,
    'seconds': seconds,
    'average': average,
    'best': peak,
    'picture': picture,
  };

  static Record fromJson(Map<String, dynamic> j) {
    // Earlier builds kept one description instead of the names.
    final names = [
      ...j['names'] as List? ?? [j['what'] ?? 'Files'],
    ].cast<String>();
    return Record(
      sending: j['sending'] as bool,
      peer: j['peer'] as String,
      names: names,
      count: j['count'] as int? ?? names.length,
      bytes: j['bytes'] as int,
      when: DateTime.fromMillisecondsSinceEpoch(j['when'] as int),
      ok: j['ok'] as bool,
      seconds: (j['seconds'] as num).toDouble(),
      average: (j['average'] as num).toDouble(),
      // Earlier builds kept a 'peak' that was up to four times too high.
      peak: (j['best'] as num? ?? 0).toDouble(),
      picture: j['picture'] as int?,
    );
  }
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
