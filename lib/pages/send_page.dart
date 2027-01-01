import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../app.dart';
import '../folder3d.dart';
import '../library.dart';
import '../model.dart';
import '../motion.dart';
import '../theme.dart';
import '../ui.dart';
import 'code_sheet.dart';

class SendPage extends StatelessWidget {
  const SendPage(this.app, {super.key, required this.wide});
  final App app;
  final bool wide;

  Model get model => app.model;

  @override
  Widget build(BuildContext context) {
    final heading = Heading(
      'Send',
      note: model.picked.isEmpty ? 'Choose files, then tap a device' : null,
      trailing: [
        Button(
          'Use a code',
          icon: Icons.qr_code_2,
          tone: Tone.tonal,
          small: true,
          onTap: model.name == null || model.busy
              ? null
              : () => showCodeSheet(context, app),
        ),
      ],
    );
    final padding = EdgeInsets.fromLTRB(
      wide ? 32 : 18,
      wide ? 28 : 12,
      wide ? 32 : 18,
      app.dockSpace,
    );
    return ListView(
      padding: padding,
      children: [
        heading,
        const SizedBox(height: 20),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 5, child: _tray(context)),
              const SizedBox(width: 20),
              Expanded(flex: 6, child: _nearby(context)),
            ],
          )
        else ...[
          _tray(context),
          const SizedBox(height: 16),
          _nearby(context),
        ],
      ],
    );
  }

  Widget _tray(BuildContext context) {
    final p = Palette.of(context);
    final items = model.picked;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Press(
              onTap: app.addFiles,
              scale: 0.97,
              child: Folder3d(open: items.isNotEmpty, width: wide ? 230 : 190),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            items.isEmpty
                ? (app.services.desktop
                      ? 'Drop files here'
                      : 'What are you sending?')
                : '${describe(model.pickedPaths)} · ${size(model.pickedBytes)}',
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: type(17, p.text, 600),
          ),
          const SizedBox(height: 4),
          Text(
            items.isEmpty ? 'Photos, videos, any file' : 'Now tap who gets it',
            textAlign: TextAlign.center,
            style: type(13, p.muted),
          ),
          AnimatedSize(
            duration: gentle,
            curve: smooth,
            alignment: Alignment.topCenter,
            child: Column(
              children: [
                if (items.isNotEmpty) const SizedBox(height: 14),
                for (final item in items.take(6))
                  _row(p, item)
                      .animate()
                      .fadeIn(duration: quick)
                      .slideY(begin: 0.25, curve: smooth),
                if (items.length > 6)
                  Text('+${items.length - 6} more', style: type(13, p.muted)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Button('Add files', icon: Icons.add, onTap: app.addFiles),
              if (app.services.desktop)
                Button(
                  'Add folder',
                  icon: Icons.create_new_folder_outlined,
                  tone: Tone.tonal,
                  onTap: app.addFolder,
                ),
              if (items.isNotEmpty)
                Button('Clear', tone: Tone.plain, onTap: model.clear),
            ],
          ),
        ],
      ),
    );
  }

  Widget _row(Palette p, Picked item) => Padding(
    key: ValueKey(item.path),
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        _thumb(p, item),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            baseName(item.path),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: type(14, p.text, 500),
          ),
        ),
        const SizedBox(width: 8),
        Text(size(item.bytes), style: type(12, p.muted)),
        const SizedBox(width: 6),
        Press(
          onTap: () => model.remove(item),
          scale: 0.8,
          child: Icon(Icons.cancel, size: 19, color: p.muted),
        ),
      ],
    ),
  );

  Widget _thumb(Palette p, Picked item) {
    if (item.folder) {
      return SizedBox(
        width: 34,
        child: Icon(Icons.folder_rounded, color: p.accent, size: 32),
      );
    }
    if (categoryOf(item.path) != Category.photos) {
      return SizedBox(width: 34, child: FileIcon(item.path, size: 38));
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.file(
        File(item.path),
        width: 34,
        height: 38,
        fit: BoxFit.cover,
        cacheWidth: 102,
        errorBuilder: (_, _, _) => FileIcon(item.path, size: 38),
      ),
    );
  }

  Widget _nearby(BuildContext context) {
    final p = Palette.of(context);
    final devices = model.devices;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Nearby', style: type(17, p.text, 600))),
              RoundIcon(
                Icons.refresh_rounded,
                tip: 'Search again',
                onTap: model.search,
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (devices.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Column(
                children: [
                  Icon(Icons.wifi_rounded, size: 38, color: p.accent)
                      .animate(onPlay: (c) => c.repeat(reverse: true))
                      .scaleXY(
                        begin: 0.9,
                        end: 1.08,
                        duration: const Duration(milliseconds: 900),
                        curve: Curves.easeInOut,
                      ),
                  const SizedBox(height: 12),
                  Text('Looking nearby…', style: type(15, p.text, 600)),
                  const SizedBox(height: 4),
                  Text(
                    'Open NearWire on the other device,\non the same Wi-Fi.',
                    textAlign: TextAlign.center,
                    style: type(13, p.muted),
                  ),
                ],
              ),
            )
          else
            LayoutBuilder(
              builder: (context, box) {
                final columns = (box.maxWidth / 130).floor().clamp(2, 4);
                final width = (box.maxWidth - 10 * (columns - 1)) / columns;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final (i, d) in devices.indexed)
                      SizedBox(
                            key: ValueKey(d.fingerprint),
                            width: width,
                            child: _device(context, d),
                          )
                          .animate()
                          .fadeIn(delay: Duration(milliseconds: 50 * i))
                          .scaleXY(begin: 0.9, curve: spring, duration: slow),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _device(BuildContext context, Device d) {
    final p = Palette.of(context);
    final offline = d.address == null;
    return Press(
      onTap: () => app.sendTo(d),
      scale: 0.93,
      child: AnimatedOpacity(
        duration: quick,
        opacity: offline ? 0.5 : 1,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          decoration: BoxDecoration(
            color: p.soft,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            children: [
              d.avatar != null
                  ? Avatar(d.avatar, size: 54)
                  : Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        color: p.surface,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(switch (kindOf(d.name)) {
                        Kind.phone => Icons.smartphone_rounded,
                        Kind.tablet => Icons.tablet_rounded,
                        Kind.laptop => Icons.laptop_mac_rounded,
                      }, color: p.text),
                    ),
              const SizedBox(height: 10),
              Text(
                d.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: type(13, p.text, 600),
              ),
              Text(
                offline ? 'Not nearby' : (d.paired ? 'Paired' : 'New'),
                style: type(12, p.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
