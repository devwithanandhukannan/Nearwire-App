// The files in the save folder: sorting them, finding them, moving them.

import 'dart:io';

import 'model.dart' show baseName, extension;

enum Category {
  photos('Photos'),
  videos('Videos'),
  audio('Sounds'),
  documents('Documents'),
  archives('Archives'),
  other('Other');

  const Category(this.label);
  final String label;
}

const _types = {
  Category.photos: 'jpg jpeg png gif webp bmp heic heif tif tiff svg raw dng',
  Category.videos: 'mp4 mov mkv avi webm m4v 3gp wmv',
  Category.audio: 'mp3 m4a wav flac aac ogg opus amr aiff',
  Category.documents:
      'pdf doc docx xls xlsx ppt pptx txt md rtf csv json xml html htm odt '
      'ods odp pages numbers key epub sql',
  Category.archives: 'zip rar 7z tar gz bz2 xz dmg iso apk',
};

final Map<String, Category> _byExtension = {
  for (final entry in _types.entries)
    for (final ext in entry.value.split(' ')) ext: entry.key,
};

Category categoryOf(String path) =>
    _byExtension[extension(path)] ?? Category.other;

class Entry {
  const Entry(this.path, this.bytes, this.modified, {this.folder = false});
  final String path;
  final int bytes;
  final DateTime modified;
  final bool folder;

  String get name => baseName(path);
  String get parent => path.substring(
    0,
    path.length - name.length - (path.length > name.length ? 1 : 0),
  );
}

/// Everything under [root], hidden files left out. Folder sizes include what
/// is inside.
Future<List<Entry>> scan(String root) async {
  final entries = <Entry>[];
  Future<int> walk(Directory folder, int depth) async {
    var total = 0;
    try {
      await for (final item in folder.list(followLinks: false)) {
        if (baseName(item.path).startsWith('.')) continue;
        final stat = await item.stat();
        if (item is File) {
          entries.add(Entry(item.path, stat.size, stat.modified));
          total += stat.size;
        } else if (item is Directory && depth < 12) {
          final bytes = await walk(item, depth + 1);
          entries.add(Entry(item.path, bytes, stat.modified, folder: true));
          total += bytes;
        }
      }
    } on FileSystemException {
      // A folder that went away or cannot be read is simply not listed.
    }
    return total;
  }

  await walk(Directory(root), 0);
  return entries;
}

enum Age {
  any('Any date'),
  today('Today'),
  week('Last 7 days'),
  month('Last 30 days'),
  custom('Choose dates…');

  const Age(this.label);
  final String label;

  /// The earliest moment that still counts, or null.
  DateTime? since(DateTime now) => switch (this) {
    Age.today => DateTime(now.year, now.month, now.day),
    Age.week => now.subtract(const Duration(days: 7)),
    Age.month => now.subtract(const Duration(days: 30)),
    _ => null,
  };
}

/// With no filter, what is directly in [folder]. With one, every matching file
/// below it. Folders first, then newest first.
List<Entry> browse(
  List<Entry> all,
  String folder, {
  String query = '',
  Category? category,
  DateTime? from,
  DateTime? until,
}) {
  final words = query.trim().toLowerCase();
  final filtering =
      words.isNotEmpty || category != null || from != null || until != null;
  bool below(Entry e) =>
      e.path.startsWith('$folder/') || e.path.startsWith('$folder\\');
  return all.where((e) {
    if (!filtering) return e.parent == folder;
    if (e.folder || !below(e)) return false;
    if (category != null && categoryOf(e.path) != category) return false;
    if (from != null && e.modified.isBefore(from)) return false;
    if (until != null && e.modified.isAfter(until)) return false;
    return e.name.toLowerCase().contains(words);
  }).toList()..sort((a, b) {
    if (a.folder != b.folder) return a.folder ? -1 : 1;
    return b.modified.compareTo(a.modified);
  });
}

Map<Category, int> totals(List<Entry> all) {
  final sums = {for (final c in Category.values) c: 0};
  for (final e in all) {
    if (!e.folder) {
      sums[categoryOf(e.path)] = sums[categoryOf(e.path)]! + e.bytes;
    }
  }
  return sums;
}

/// A single folder or file name that cannot point anywhere else.
bool validName(String name) =>
    name.trim().isNotEmpty &&
    !name.startsWith('.') &&
    !RegExp(r'[/\\:*?"<>|\x00-\x1f]').hasMatch(name);

String join(String folder, String name) =>
    '$folder${Platform.pathSeparator}$name';

/// A path in [folder] for [name] that does not replace anything.
Future<String> freeName(String folder, String name) async {
  var target = join(folder, name);
  final dot = name.lastIndexOf('.');
  final stem = dot <= 0 ? name : name.substring(0, dot);
  final ext = dot <= 0 ? '' : name.substring(dot);
  for (
    var n = 2;
    await FileSystemEntity.type(target) != FileSystemEntityType.notFound;
    n++
  ) {
    target = join(folder, '$stem $n$ext');
  }
  return target;
}

Future<void> createFolder(String parent, String name) async {
  if (!validName(name)) throw const FileSystemException('Not a usable name');
  await Directory(join(parent, name.trim())).create();
}

Future<void> move(Entry entry, String folder) async {
  if (folder == entry.parent || folder == entry.path) return;
  if (folder.startsWith('${entry.path}${Platform.pathSeparator}')) {
    throw const FileSystemException('A folder cannot go inside itself');
  }
  final target = await freeName(folder, entry.name);
  await (entry.folder ? Directory(entry.path) : File(entry.path)).rename(
    target,
  );
}

Future<void> rename(Entry entry, String name) async {
  if (!validName(name)) throw const FileSystemException('Not a usable name');
  if (name.trim() == entry.name) return;
  final target = await freeName(entry.parent, name.trim());
  await (entry.folder ? Directory(entry.path) : File(entry.path)).rename(
    target,
  );
}

Future<void> delete(Entry entry) => (entry.folder
    ? Directory(entry.path).delete(recursive: true)
    : File(entry.path).delete());

/// Moves the loose files in [folder] into one folder per kind.
Future<int> tidy(List<Entry> all, String folder) async {
  var moved = 0;
  for (final e in all.where((e) => !e.folder && e.parent == folder)) {
    final target = join(folder, categoryOf(e.path).label);
    await Directory(target).create();
    await move(e, target);
    moved++;
  }
  return moved;
}
