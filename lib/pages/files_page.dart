// Everything in the save folder: browse, search, filter, organise.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../app.dart';
import '../library.dart' as lib;
import '../library.dart' show Age, Category, Entry;
import '../model.dart' show baseName, size;
import '../motion.dart';
import '../theme.dart';
import '../ui.dart';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String day(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

class FilesPage extends StatefulWidget {
  const FilesPage(this.app, {super.key, required this.wide});
  final App app;
  final bool wide;

  @override
  State<FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends State<FilesPage> {
  List<Entry>? _all;
  String? _folder;
  final _search = TextEditingController();
  Category? _category;
  Age _age = Age.any;
  DateTimeRange? _range;
  int _seen = -1;

  App get app => widget.app;
  String get _root => app.model.saveTo ?? '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final entries = await app.services.list(_root);
    if (mounted) setState(() => _all = entries);
  }

  /// Runs a file operation, says what went wrong, and reads the folder again.
  Future<void> _do(Future<void> Function() action) async {
    try {
      await action();
    } on FileSystemException catch (e) {
      app.say(e.message.isEmpty ? 'That did not work' : e.message);
    }
    await _load();
  }

  Future<String?> _ask(String title, String action, [String initial = '']) {
    final text = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog.adaptive(
        title: Text(title),
        content: Material(
          type: MaterialType.transparency,
          child: TextField(
            controller: text,
            autofocus: true,
            onSubmitted: (v) => Navigator.pop(dialog, v),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, text.text),
            child: Text(action),
          ),
        ],
      ),
    );
  }

  Future<bool> _confirm(String title, String note) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog.adaptive(
          title: Text(title),
          content: Text(note),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Delete', style: TextStyle(color: bad)),
            ),
          ],
        ),
      ) ??
      false;

  Future<String?> _chooseFolder(Entry moving) {
    final p = Palette.of(context);
    final folders = [
      _root,
      for (final e in _all!)
        if (e.folder && e.path != moving.path) e.path,
    ];
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: p.surface,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 14),
          children: [
            for (final f in folders)
              ListTile(
                leading: Icon(Icons.folder_rounded, color: p.accent),
                title: Text(
                  f == _root ? baseName(_root) : f.substring(_root.length + 1),
                  style: type(14, p.text, 500),
                ),
                onTap: () => Navigator.pop(sheet, f),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _open(Entry e) async {
    if (e.folder) {
      setState(() => _folder = e.path);
    } else if (lib.categoryOf(e.path) == Category.photos) {
      await Navigator.of(context).push(
        PageRouteBuilder<void>(
          opaque: false,
          barrierColor: Colors.black,
          transitionDuration: gentle,
          pageBuilder: (context, _, _) => _Viewer(e),
          transitionsBuilder: (_, a, _, child) => FadeTransition(
            opacity: a,
            child: ScaleTransition(
              scale: a
                  .drive(CurveTween(curve: spring))
                  .drive(Tween(begin: 0.92, end: 1)),
              child: child,
            ),
          ),
        ),
      );
    } else {
      await app.services.open(e.path);
    }
  }

  Future<void> _act(String action, Entry e) async {
    switch (action) {
      case 'open':
        await _open(e);
      case 'send':
        await app.model.addPaths([e.path]);
        app.say('Added. Open Send and tap a device.');
      case 'move':
        final to = await _chooseFolder(e);
        if (to != null) await _do(() => lib.move(e, to));
      case 'rename':
        final name = await _ask('Rename', 'Rename', e.name);
        if (name != null) await _do(() => lib.rename(e, name));
      case 'delete':
        final sure = await _confirm(
          'Delete ${e.name}?',
          e.folder
              ? 'The folder and everything in it are deleted for good.'
              : 'The file is deleted for good.',
        );
        if (sure) await _do(() => lib.delete(e));
    }
  }

  Future<void> _pickAge(Age age) async {
    if (age == Age.custom) {
      final now = DateTime.now();
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: now,
        initialDateRange: _range,
      );
      if (range == null) return;
      _range = range;
    }
    setState(() => _age = age);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    if (_root.isEmpty) return const SizedBox.shrink();
    // Read again whenever something arrived or the folder changed.
    if (_seen != app.model.libraryVersion) {
      _seen = app.model.libraryVersion;
      _load();
    }
    var folder = _folder ?? _root;
    if (!folder.startsWith(_root)) folder = _root;
    final custom = _age == Age.custom ? _range : null;
    final all = _all ?? const <Entry>[];
    final items = lib.browse(
      all,
      folder,
      query: _search.text,
      category: _category,
      from: custom?.start ?? _age.since(DateTime.now()),
      until: custom?.end.add(const Duration(days: 1)),
    );
    final side = widget.wide ? 32.0 : 18.0;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        side,
        widget.wide ? 28 : 12,
        side,
        app.dockSpace,
      ),
      children: [
        Heading(
          folder == _root ? 'Files' : baseName(folder),
          note: folder == _root
              ? baseName(_root)
              : folder.substring(_root.length + 1),
          trailing: [
            if (folder != _root)
              RoundIcon(
                Icons.arrow_back_rounded,
                tip: 'Back',
                onTap: () => setState(() {
                  _folder = folder.substring(
                    0,
                    folder.length - baseName(folder).length - 1,
                  );
                }),
              ),
            RoundIcon(
              Icons.create_new_folder_outlined,
              tip: 'New folder',
              onTap: () async {
                final name = await _ask('New folder', 'Create');
                if (name != null) {
                  await _do(() => lib.createFolder(folder, name));
                }
              },
            ),
            RoundIcon(
              Icons.auto_awesome_motion_outlined,
              tip: 'Sort into folders by type',
              onTap: () => _do(() async {
                final moved = await lib.tidy(all, folder);
                app.say(
                  moved == 0 ? 'Nothing to sort here' : 'Sorted $moved files',
                );
              }),
            ),
            if (app.services.desktop)
              RoundIcon(
                Icons.open_in_new_rounded,
                tip: 'Show in the file manager',
                onTap: () => app.services.open(folder),
              ),
          ],
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _search,
          style: type(15, p.text),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Search',
            hintStyle: type(15, p.muted),
            prefixIcon: Icon(Icons.search_rounded, color: p.muted),
            filled: true,
            fillColor: p.soft,
            isDense: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              PopupMenuButton<Age>(
                tooltip: 'Filter by date',
                onSelected: _pickAge,
                color: p.surface,
                itemBuilder: (_) => [
                  for (final age in Age.values)
                    PopupMenuItem(value: age, child: Text(age.label)),
                ],
                child: IgnorePointer(
                  child: Choice(
                    custom != null
                        ? '${day(custom.start)} – ${day(custom.end)}'
                        : _age.label,
                    icon: Icons.calendar_today_rounded,
                    selected: _age != Age.any,
                    onTap: () {},
                  ),
                ),
              ),
              const SizedBox(width: 8),
              for (final c in [null, ...Category.values]) ...[
                Choice(
                  c?.label ?? 'All',
                  selected: _category == c,
                  onTap: () => setState(() => _category = c),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_all == null)
          const Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CircularProgressIndicator.adaptive()),
          )
        else if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: all.isEmpty
                ? const Blank(
                    Icons.inbox_outlined,
                    'Nothing here yet',
                    'Files you receive appear here.',
                  )
                : const Blank(
                    Icons.search_off_rounded,
                    'No matches',
                    'Try another word, type or date.',
                  ),
          )
        else
          Panel(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (final (i, e) in items.take(300).indexed)
                  _row(p, e)
                      .animate(key: ValueKey(e.path))
                      .fadeIn(
                        delay: Duration(milliseconds: 22 * (i > 12 ? 12 : i)),
                        duration: quick,
                      )
                      .slideY(begin: 0.2, curve: smooth),
              ],
            ),
          ),
      ],
    );
  }

  Widget _row(Palette p, Entry e) => InkWell(
    onTap: () => _open(e),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            height: 44,
            child: e.folder
                ? Icon(Icons.folder_rounded, size: 40, color: p.accent)
                : lib.categoryOf(e.path) == Category.photos
                ? Hero(
                    tag: e.path,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.file(
                        File(e.path),
                        fit: BoxFit.cover,
                        cacheWidth: 132,
                        errorBuilder: (_, _, _) => FileIcon(e.path),
                      ),
                    ),
                  )
                : Center(child: FileIcon(e.path)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type(14, p.text, 600),
                ),
                Text(
                  '${size(e.bytes)} · ${day(e.modified)}',
                  style: type(12, p.muted),
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            color: p.surface,
            icon: Icon(Icons.more_horiz_rounded, color: p.muted),
            onSelected: (action) => _act(action, e),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'open', child: Text('Open')),
              PopupMenuItem(value: 'send', child: Text('Send to a device')),
              PopupMenuItem(value: 'move', child: Text('Move to…')),
              PopupMenuItem(value: 'rename', child: Text('Rename')),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
    ),
  );
}

class _Viewer extends StatelessWidget {
  const _Viewer(this.entry);
  final Entry entry;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => Navigator.pop(context),
    child: SafeArea(
      child: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              child: Hero(
                tag: entry.path,
                child: Image.file(
                  File(entry.path),
                  errorBuilder: (_, _, _) =>
                      Center(child: FileIcon(entry.path, size: 120)),
                ),
              ),
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: IconButton(
              icon: const Icon(Icons.close_rounded, color: Colors.white),
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ],
      ),
    ),
  );
}
