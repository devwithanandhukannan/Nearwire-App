// What others see: a name and a picture. Kept on this device only.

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

class Profile {
  const Profile(this.name, this.avatar);
  final String? name;
  final int? avatar;

  static File _file(String home) =>
      File('$home${Platform.pathSeparator}profile.json');

  static Profile load(String home) {
    try {
      final json = jsonDecode(_file(home).readAsStringSync()) as Map;
      return Profile(json['name'] as String?, json['avatar'] as int?);
    } catch (_) {
      // Nothing saved yet, or not readable: use the device's own name.
      return const Profile(null, null);
    }
  }

  void save(String home) {
    Directory(home).createSync(recursive: true);
    _file(home).writeAsStringSync(jsonEncode({'name': name, 'avatar': avatar}));
  }
}
