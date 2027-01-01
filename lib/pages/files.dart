// Files: glass folders, recent files by type, search and filters.

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../app.dart';
import '../depth.dart';
import '../file_icon.dart';
import '../folder.dart';
import '../icons.dart';
import '../library.dart';
import '../model.dart';
import '../theme.dart';
import '../ui.dart';
import 'page.dart';
import 'sheets.dart';

const _icons = 108.0;

class FilesPage extends StatefulWidget {
  const FilesPage(this.app, {super.key, required this.onDeleted});
  final App app;

  /// Offers to undo a deletion.
  final void Function(String name, Future<void> Function() undo) onDeleted;

  @override
  State<FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends State<FilesPage> {
  late final _search = TextEditingController(text: widget.app.filters.query);

  App get app => widget.app;

  @override
  void initState() {
    super.initState();
    unawaited(app.refreshFiles());
  }

  @override
  void didUpdateWidget(FilesPage old) {
    super.didUpdateWidget(old);
    if (_search.text != app.filters.query) _search.text = app.filters.query;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _try(Future<void> Function() change) async {
    try {
      await change();
    } on FileSystemException catch (e) {
      app.say('That didn’t work', e.message);
    }
    await app.refreshFiles();
  }

  Future<void> _newFolder(String parent) async {
    final name = await askName(context, 'New folder', '', 'Create');
    if (name == null || name.trim().isEmpty) return;
    await _try(() => createFolder(parent, name));
  }

  Future<void> _delete(Entry e) async {
    final root = app.root;
    String? where;
    await _try(() async => where = await trash(e, root));
    if (where == null) return;
    widget.onDeleted(e.name, () => _try(() => restore(e, where!)));
  }

  Future<void> _rename(Entry e) async {
    final name = await askName(
      context,
      e.folder ? 'Rename folder' : 'Rename file',
      e.name,
      'Save',
    );
    if (name == null || name.trim().isEmpty) return;
    await _try(() async {
      await rename(e, name);
      // Keep the marks with the file.
      final to = join(e.parent, name.trim());
      if (app.settings.fresh.remove(e.path)) app.settings.fresh.add(to);
      final sender = app.settings.from.remove(e.path);
      if (sender != null) app.settings.from[to] = sender;
      if (app.folder == e.path) app.folder = to;
    });
  }

  Future<void> _move(Entry e) async {
    final root = app.root;
    final to = await sheet<String>(context, (context) {
      final p = Palette.of(context);
      final folders = [
        root,
        for (final f in app.files)
          if (f.folder &&
              f.path != e.path &&
              !f.path.startsWith('${e.path}${Platform.pathSeparator}'))
            f.path,
      ];
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sheetTitle(context, 'Move to'),
          const SizedBox(height: 14),
          for (final path in folders)
            Press(
              onTap: () => Navigator.pop(context, path),
              selected: path == e.parent,
              radius: 14,
              scale: .98,
              child: Container(
                constraints: const BoxConstraints(minHeight: 50),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    const GlassFolder(width: 40),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Text(
                        path == root
                            ? app.folderName(root)
                            : path.substring(root.length + 1),
                        style: type(14, p.ink, 600),
                      ),
                    ),
                    if (path == e.parent) Ic(Glyph.tick, color: p.link),
                  ],
                ),
              ),
            ),
        ],
      );
    });
    if (to != null) await _try(() => move(e, to));
  }

  Future<void> _details(Entry e) async {
    app.seen(e.path);
    final from = app.settings.from[e.path];
    await sheet<void>(context, (context) {
      final p = Palette.of(context);
      Widget prop(String label, String value) => Padding(
        padding: const EdgeInsets.only(top: 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: type(14, p.sub)),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: type(14, p.ink),
              ),
            ),
          ],
        ),
      );
      void then(Future<void> Function() action) {
        Navigator.pop(context);
        unawaited(action());
      }

      Widget buttons(List<Btn> all) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(
          children: [
            for (final (i, b) in all.indexed) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(child: b),
            ],
          ],
        ),
      );

      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              FileIcon(e.name, width: 56, folder: e.folder),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    sheetTitle(context, e.name),
                    Text(size(e.bytes), style: type(12, p.sub)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          prop(
            'Folder',
            e.parent == app.root
                ? app.folderName(app.root)
                : app.folderName(e.parent),
          ),
          prop('From', from ?? 'Not known'),
          prop('Added', '${day(e.modified)}, ${time(e.modified)}'),
          const SizedBox(height: 10),
          buttons([
            Btn(
              'Move',
              tone: Tone.quiet,
              grow: true,
              onTap: () => then(() => _move(e)),
            ),
            Btn(
              'Rename',
              tone: Tone.quiet,
              grow: true,
              onTap: () => then(() => _rename(e)),
            ),
            Btn(
              'Delete',
              tone: Tone.red,
              grow: true,
              onTap: () => then(() => _delete(e)),
            ),
          ]),
          buttons([
            Btn(
              'Send',
              tone: Tone.quiet,
              grow: true,
              onTap: () => then(() => app.addPaths([e.path])),
            ),
            Btn(
              'Open',
              grow: true,
              onTap: () => then(() => app.openFile(e.path)),
            ),
          ]),
        ],
      );
    });
  }

  Future<void> _editFolder(Entry folder) async {
    final action = await sheet<String>(
      context,
      (context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sheetTitle(context, folder.name),
          const SizedBox(height: 16),
          for (final (label, value, tone) in const [
            ('Rename', 'rename', Tone.quiet),
            ('Move', 'move', Tone.quiet),
            ('Send', 'send', Tone.quiet),
            ('Delete', 'delete', Tone.red),
            ('Close', '', Tone.main),
          ]) ...[
            Btn(
              label,
              tone: tone,
              grow: true,
              onTap: () => Navigator.pop(context, value),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
    switch (action) {
      case 'rename':
        await _rename(folder);
      case 'move':
        await _move(folder);
      case 'send':
        await app.addPaths([folder.path]);
      case 'delete':
        app.folder = null;
        await _delete(folder);
        app.update();
    }
  }

  Future<void> _dates(bool start) async {
    final filters = app.filters;
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: (start ? filters.from : filters.until) ?? now,
      firstDate: DateTime(2000),
      lastDate: now,
    );
    if (picked == null) return;
    start ? filters.from = picked : filters.until = picked;
    app.update();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final filters = app.filters;
    final root = app.root;
    final open = app.folder == null
        ? null
        : app.files.where((e) => e.folder && e.path == app.folder).firstOrNull;
    final here = open?.path ?? root;
    final (from, until) = filters.range(DateTime.now());
    final found = matching(
      app.files,
      folder: open?.path,
      query: filters.query,
      category: filters.category,
      from: from,
      until: until,
      order: filters.order,
      senders: app.settings.from,
    );
    // The top shows recent files from everywhere; a folder shows what is in it.
    final list = open != null && !filters.active
        ? found.where((e) => e.parent == open.path).toList()
        : found.take(filters.active ? 300 : 24).toList();
    final folders = filters.active
        ? const <Entry>[]
        : foldersIn(app.files, here);
    final search = Field(
      controller: _search,
      hint: 'Search files',
      label: 'Search files',
      glyph: Glyph.search,
      color: p.card,
      onChanged: (v) {
        filters.query = v;
        app.update();
      },
    );
    final selects = [
      _Select<Category?>(
        label: 'Type',
        value: filters.category,
        options: {
          null: 'All types',
          for (final c in Category.values) c: c.label,
        },
        onChanged: (v) {
          filters.category = v;
          app.update();
        },
      ),
      _Select<int?>(
        label: 'Date',
        value: filters.days,
        options: const {
          null: 'Any date',
          0: 'Today',
          7: 'Last 7 days',
          30: 'Last 30 days',
          -1: 'Choose dates',
        },
        onChanged: (v) {
          filters.days = v;
          app.update();
        },
      ),
      _Select<Order>(
        label: 'Sort',
        value: filters.order,
        options: {for (final o in Order.values) o: o.label},
        onChanged: (v) {
          filters.order = v;
          app.update();
        },
      ),
    ];
    return PageFrame(
      children: [
        TopBar(
          open?.name ?? 'Files',
          above: open == null
              ? null
              : Press(
                  label: 'Back to files',
                  onTap: () {
                    app.folder = open.parent == root ? null : open.parent;
                    app.update();
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Ic(Glyph.back, size: 18, color: p.link),
                      const SizedBox(width: 3),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          open.parent == root
                              ? 'Files'
                              : app.folderName(open.parent),
                          style: type(14, p.link, 600),
                        ),
                      ),
                    ],
                  ),
                ),
          trailing: Btn(
            'New folder',
            tone: Tone.quiet,
            glyph: Glyph.plus,
            onTap: () => _newFolder(here),
          ),
        ),
        const SizedBox(height: 12),
        if (narrow(context)) ...[
          search,
          const SizedBox(height: 8),
          Row(
            children: [
              for (final (i, s) in selects.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: s),
              ],
            ],
          ),
        ] else
          Row(
            children: [
              Expanded(child: search),
              for (final s in selects) ...[const SizedBox(width: 10), s],
            ],
          ),
        if (filters.days == -1)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                Btn(
                  filters.from == null ? 'From' : 'From ${day(filters.from!)}',
                  tone: Tone.quiet,
                  onTap: () => _dates(true),
                ),
                Btn(
                  filters.until == null ? 'To' : 'To ${day(filters.until!)}',
                  tone: Tone.quiet,
                  onTap: () => _dates(false),
                ),
              ],
            ),
          ),
        const SizedBox(height: 22),
        if (folders.isNotEmpty) ...[
          Wrap(
            spacing: narrow(context) ? 4 : 12,
            runSpacing: 14,
            children: [
              for (final f in folders)
                _Folder(
                  app,
                  f,
                  width: narrow(context)
                      ? (MediaQuery.sizeOf(context).width - 40) / 3
                      : 132,
                  onDrop: (file) => _try(() => move(file, f.path)),
                  onMore: () => _editFolder(f),
                ),
            ],
          ),
          const SizedBox(height: 26),
        ],
        if (list.isNotEmpty) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                filters.active
                    ? count(list.length, 'result')
                    : open != null
                    ? count(list.length)
                    : 'Recent',
                style: type(15, p.ink, 700, 0),
              ),
              if (open != null)
                Btn(
                  'Edit folder',
                  tone: Tone.quiet,
                  onTap: () => _editFolder(open),
                ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, box) {
              final columns = narrow(context)
                  ? 3
                  : (box.maxWidth / _icons).floor();
              final width = (box.maxWidth - (columns - 1) * 4) / columns;
              return Wrap(
                spacing: 4,
                runSpacing: 10,
                children: [
                  for (final f in list)
                    _File(app, f, width: width, onTap: () => _details(f)),
                ],
              );
            },
          ),
        ] else if (filters.active)
          Empty(
            'No matching files',
            'Try another name, type or date.',
            action: Btn(
              'Clear filters',
              tone: Tone.quiet,
              onTap: () {
                filters.clear();
                app.update();
              },
            ),
          )
        else if (folders.isEmpty)
          Empty(
            open == null ? 'No files yet' : 'This folder is empty',
            open == null
                ? 'Files you receive show up here.'
                : 'Move files here, or save received files here.',
            action: open == null
                ? null
                : Btn(
                    'Edit folder',
                    tone: Tone.quiet,
                    onTap: () => _editFolder(open),
                  ),
          ),
      ],
    );
  }
}

class _Select<T> extends StatelessWidget {
  const _Select({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      button: true,
      label: '$label, ${options[value]}',
      child: PopupMenuButton<(T,)>(
        tooltip: label,
        color: p.card,
        elevation: 12,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        position: PopupMenuPosition.under,
        // Wrapped, because a menu treats a null value as dismissed.
        onSelected: (v) => onChanged(v.$1),
        itemBuilder: (context) => [
          for (final e in options.entries)
            PopupMenuItem(
              value: (e.key,),
              child: Row(
                children: [
                  Expanded(child: Text(e.value, style: type(14, p.ink))),
                  if (e.key == value) Ic(Glyph.tick, size: 16, color: p.link),
                ],
              ),
            ),
        ],
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: p.card,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  options[value]!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type(14, p.ink, 600),
                ),
              ),
              const SizedBox(width: 6),
              RotatedBox(
                quarterTurns: 1,
                child: Ic(Glyph.chevron, size: 13, color: p.sub),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Folder extends StatefulWidget {
  const _Folder(
    this.app,
    this.folder, {
    required this.width,
    required this.onDrop,
    required this.onMore,
  });

  final App app;
  final Entry folder;
  final double width;
  final ValueChanged<Entry> onDrop;
  final VoidCallback onMore;

  @override
  State<_Folder> createState() => _FolderState();
}

class _FolderState extends State<_Folder> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final app = widget.app;
    final f = widget.folder;
    final inside = app.files
        .where((e) => !e.folder && e.parent == f.path)
        .toList();
    return SizedBox(
      width: widget.width,
      child: DragTarget<Entry>(
        onAcceptWithDetails: (d) => widget.onDrop(d.data),
        builder: (context, over, _) => Rise(
          child: MouseRegion(
            onEnter: (_) => setState(() => _hover = true),
            onExit: (_) => setState(() => _hover = false),
            child: Press(
              label:
                  'Folder ${f.name}, ${count(inside.length)}, ${size(f.bytes)}',
              radius: 22,
              onTap: () {
                app.folder = f.path;
                app.update();
              },
              onLongPress: widget.onMore,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  children: [
                    GlassFolder(
                      width: narrow(context) ? 90 : 99,
                      open: _hover || over.isNotEmpty,
                      papers: [
                        for (final e in inside.take(3)) fileColor(e.name),
                      ],
                    ),
                    const SizedBox(height: 9),
                    Text(
                      f.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type(13, p.ink, 600),
                    ),
                    Text(
                      '${count(inside.length)}, ${size(f.bytes)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type(12, p.sub),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _File extends StatelessWidget {
  const _File(this.app, this.file, {required this.width, required this.onTap});
  final App app;
  final Entry file;
  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final fresh = app.settings.fresh.contains(file.path);
    final tile = SizedBox(
      width: width,
      child: Press(
        label:
            '${fresh ? 'New, ' : ''}${file.name}, ${size(file.bytes)}, ${day(file.modified)}',
        radius: 20,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 12, 6, 8),
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  FileIcon(file.name, width: 52),
                  if (fresh)
                    const Positioned(right: -5, top: -3, child: Dot(size: 12)),
                ],
              ),
              const SizedBox(height: 13),
              Text(
                file.name,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: type(13, p.ink),
              ),
              Text(size(file.bytes), style: type(12, p.sub)),
              Text(day(file.modified), style: type(12, p.sub)),
            ],
          ),
        ),
      ),
    );
    if (!app.services.desktop) return tile;
    // With a mouse, drag a file onto a folder.
    return Draggable<Entry>(
      data: file,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: FileIcon(file.name, width: 44),
      childWhenDragging: Opacity(opacity: .35, child: tile),
      child: tile,
    );
  }
}
