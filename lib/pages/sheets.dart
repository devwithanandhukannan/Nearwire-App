// The sheets: connect with a code, where to save, a name, and a file.

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../app.dart';
import '../folder.dart';
import '../icons.dart';
import '../scan.dart';
import '../theme.dart';
import '../ui.dart';

const _samplePapers = [Color(0xFF3F7BF6), Color(0xFFD92D26), Color(0xFF279A61)];

Future<void> showCodeSheet(BuildContext context, App app) async {
  // A ticket works once, for five minutes, so take a new one each time.
  final ticket = app.model.run('ticket')?['ticket'] as String?;
  final theirs = await sheet<String>(context, (_) => _CodeSheet(app, ticket));
  if (theirs == null || theirs.trim().isEmpty) return;
  if (!theirs.trim().startsWith('nearwire://')) {
    app.say('That isn’t a NearWire code', 'Check it and try again.');
    return;
  }
  if (app.model.picked.isEmpty) await app.addFiles();
  app.model.sendWithTicket(theirs);
}

class _CodeSheet extends StatefulWidget {
  const _CodeSheet(this.app, this.ticket);
  final App app;
  final String? ticket;

  @override
  State<_CodeSheet> createState() => _CodeSheetState();
}

class _CodeSheetState extends State<_CodeSheet> {
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _use() {
    final text = _input.text.trim();
    if (text.startsWith('nearwire://')) {
      Navigator.pop(context, text);
    } else if (text.isNotEmpty) {
      // Anything else is taken as an address.
      widget.app.model.pairByAddress(text);
      Navigator.pop(context);
    }
  }

  Future<void> _scan() async {
    final text = await Navigator.of(
      context,
    ).push<String>(CupertinoPageRoute(builder: (_) => const Scanner()));
    if (text != null && mounted) Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final app = widget.app;
    final address = app.model.address;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        sheetTitle(context, 'Connect with a code'),
        const SizedBox(height: 6),
        Text(
          'If a device doesn’t show up, scan this on it. Both still need the '
          'same Wi-Fi or hotspot. Only show it to people you trust.',
          style: type(13, p.sub),
        ),
        const SizedBox(height: 16),
        Center(
          child: Container(
            width: 210,
            height: 210,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
            ),
            child: widget.ticket == null
                ? Center(
                    child: Text(
                      'Connect to a network first.',
                      textAlign: TextAlign.center,
                      style: type(13, Colors.black),
                    ),
                  )
                : Semantics(
                    label: 'Your pairing code',
                    image: true,
                    child: QrImageView(
                      data: widget.ticket!,
                      padding: EdgeInsets.zero,
                    ),
                  ),
          ),
        ),
        if (address != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: SelectableText(
              'Your address: $address',
              textAlign: TextAlign.center,
              style: type(12, p.sub),
            ),
          ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            if (app.services.canScan) Btn('Scan their code', onTap: _scan),
            Btn(
              'Copy mine',
              tone: Tone.quiet,
              onTap: widget.ticket == null
                  ? null
                  : () async {
                      await Clipboard.setData(
                        ClipboardData(text: widget.ticket!),
                      );
                      app.say(
                        'Code copied',
                        'Paste it on the other device.',
                        false,
                      );
                    },
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Field(
                controller: _input,
                hint: 'Their code or address',
                label: 'Their code or address',
                onSubmitted: (_) => _use(),
              ),
            ),
            const SizedBox(width: 10),
            Btn('Connect', onTap: _use),
          ],
        ),
      ],
    );
  }
}

/// One choice in a list, with a tick when it is the current one.
class _Option extends StatelessWidget {
  const _Option(this.title, this.note, this.chosen, this.onTap, {this.icon});
  final String title, note;
  final bool chosen;
  final VoidCallback onTap;
  final Widget? icon;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Press(
      onTap: onTap,
      selected: chosen,
      radius: 14,
      scale: .98,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: chosen ? blue.withValues(alpha: .12) : null,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            icon ?? const GlassFolder(width: 45, papers: _samplePapers),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: type(14, p.ink, 600)),
                  if (note.isNotEmpty)
                    Text(
                      note,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: type(12, p.sub),
                    ),
                ],
              ),
            ),
            if (chosen) Ic(Glyph.tick, color: p.link),
          ],
        ),
      ),
    );
  }
}

/// The places this system lets the app save to, plus any folder on computers.
class SaveFolders extends StatefulWidget {
  const SaveFolders(this.app, {super.key, this.onDone});
  final App app;
  final VoidCallback? onDone;

  @override
  State<SaveFolders> createState() => _SaveFoldersState();
}

class _SaveFoldersState extends State<SaveFolders> {
  late final Future<(Map<String, String>, String)> _choices = () async {
    final services = widget.app.services;
    return (await services.saveChoices(), await services.defaultSaveFolder());
  }();

  Future<void> _use(String path) async {
    await widget.app.useFolder(path);
    widget.onDone?.call();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _choices,
    builder: (context, snapshot) {
      final app = widget.app;
      final (choices, usual) = snapshot.data ?? (const <String, String>{}, '');
      final current = app.root;
      final all = {
        ...choices,
        if (choices.isEmpty && usual.isNotEmpty) 'NearWire in Downloads': usual,
        if (current.isNotEmpty &&
            current != usual &&
            !choices.containsValue(current))
          app.folderName(current): current,
      };
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final e in all.entries)
            _Option(e.key, e.value, current == e.value, () => _use(e.value)),
          if (app.services.desktop)
            _Option(
              'Choose another folder',
              '',
              false,
              () async {
                await app.chooseSaveFolder();
                widget.onDone?.call();
              },
              icon: SizedBox(
                width: 45,
                child: Center(
                  child: Ic(Glyph.plus, color: Palette.of(context).ink),
                ),
              ),
            ),
        ],
      );
    },
  );
}

Future<void> pickSaveFolder(BuildContext context, App app) => sheet<void>(
  context,
  (context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      sheetTitle(context, 'Save received files to'),
      const SizedBox(height: 14),
      SaveFolders(app, onDone: () => Navigator.of(context).maybePop()),
      const SizedBox(height: 14),
      Btn(
        'Cancel',
        tone: Tone.quiet,
        grow: true,
        onTap: () => Navigator.pop(context),
      ),
    ],
  ),
);

/// Asks before something is deleted.
Future<bool> askDelete(BuildContext context, String title, String text) async =>
    await sheet<bool>(
      context,
      (context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sheetTitle(context, title),
          const SizedBox(height: 6),
          Text(text, style: type(13, Palette.of(context).sub)),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Btn(
                  'Keep',
                  tone: Tone.quiet,
                  grow: true,
                  onTap: () => Navigator.pop(context, false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Btn(
                  'Delete',
                  tone: Tone.red,
                  glyph: Glyph.trash,
                  grow: true,
                  onTap: () => Navigator.pop(context, true),
                ),
              ),
            ],
          ),
        ],
      ),
    ) ??
    false;

/// Asks for a name. Null if the user backs out.
Future<String?> askName(
  BuildContext context,
  String title,
  String value,
  String confirm,
) {
  final input = TextEditingController(text: value)
    ..selection = TextSelection(baseOffset: 0, extentOffset: value.length);
  return sheet<String>(
    context,
    (context) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        sheetTitle(context, title),
        const SizedBox(height: 14),
        Field(
          controller: input,
          label: title,
          autofocus: true,
          maxLength: 100,
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Btn(
                'Cancel',
                tone: Tone.quiet,
                grow: true,
                onTap: () => Navigator.pop(context),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Btn(
                confirm,
                grow: true,
                onTap: () => Navigator.pop(context, input.text),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}
