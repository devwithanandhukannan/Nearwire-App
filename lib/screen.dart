import 'dart:io';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'model.dart';
import 'motion.dart';
import 'scan.dart';
import 'theme.dart';
import 'widgets.dart';

final _desktop = Platform.isMacOS || Platform.isWindows || Platform.isLinux;
final _phone = Platform.isAndroid || Platform.isIOS;

/// The one screen. What it shows follows what the model is doing.
class Screen extends StatefulWidget {
  const Screen(this.model, this.palette, {super.key, this.onProfile});

  /// Called after the name or picture changed, to remember them.
  final void Function(String name, int? avatar)? onProfile;
  final Model model;
  final Palette palette;

  @override
  State<Screen> createState() => _ScreenState();
}

class _ScreenState extends State<Screen> {
  /// This device's pairing ticket while "Use a code" is open.
  String? _ticket;
  bool _codeOpen = false;

  Model get model => widget.model;
  Palette get palette => widget.palette;

  void _openCode() {
    setState(() {
      _codeOpen = true;
      // A ticket works once, for five minutes, so take a new one each time.
      _ticket = model.run('ticket')?['ticket'] as String?;
    });
  }

  void _closeCode() => setState(() {
    _codeOpen = false;
    _ticket = null;
  });

  Future<void> _pickFiles() async {
    final files = await FilePicker.pickFiles();
    await model.addPaths([for (final f in files) ?f.path]);
  }

  Future<void> _pickFolder() async {
    final folder = await FilePicker.pickDirectory();
    if (folder != null) await model.addPaths([folder.toFilePath()]);
  }

  Future<void> _tap(Device device) async {
    if (model.busy || model.reaching || model.question != null) return;
    if (model.picked.isEmpty) await _pickFiles();
    model.showReceive(false);
    model.sendTo(device);
  }

  Future<void> _options(Device device) async {
    if (!device.paired) return;
    final forget = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: palette.sheet,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(device.name, style: display(22, palette.onSheet)),
              const SizedBox(height: 6),
              Text(
                'Forgetting means comparing a code again next time.',
                style: body(14, palette.muted),
              ),
              const SizedBox(height: 20),
              BigButton(
                'Forget this device',
                palette,
                onTap: () => Navigator.pop(sheet, true),
              ),
            ],
          ),
        ),
      ),
    );
    if (forget ?? false) model.forget(device);
  }

  Future<void> _editProfile() async {
    final result = await showModalBottomSheet<(String, int?)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: palette.sheet,
      builder: (_) =>
          ProfileSheet(palette, name: model.name, avatar: model.avatar),
    );
    if (result == null) return;
    final (name, avatar) = result;
    if (model.setProfile(name, avatar)) {
      widget.onProfile?.call(model.name!, avatar);
    }
  }

  Future<void> _useTheirCode(String? ticket) async {
    if (ticket == null || ticket.trim().isEmpty) return;
    if (!ticket.trim().startsWith('nearwire://')) {
      model.onNotice?.call('That is not a NearWire code');
      return;
    }
    if (model.picked.isEmpty) await _pickFiles();
    _closeCode();
    model.showReceive(false);
    model.sendWithTicket(ticket);
  }

  Future<void> _scan() async {
    final text = await Navigator.of(
      context,
    ).push<String>(CupertinoPageRoute(builder: (_) => const Scanner()));
    await _useTheirCode(text);
  }

  Future<String?> _prompt(String title, String hint) {
    final text = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title, style: display(20, palette.onSheet)),
        backgroundColor: palette.sheet,
        content: TextField(
          controller: text,
          autofocus: true,
          style: body(15, palette.onSheet),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: body(15, palette.muted),
          ),
          onSubmitted: (value) => Navigator.pop(dialog, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text('Cancel', style: body(15, palette.muted, 700)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, text.text),
            child: Text('OK', style: body(15, palette.onSheet, 700)),
          ),
        ],
      ),
    );
  }

  String get _headline {
    final q = model.question;
    if (q is Offer) {
      return '${model.displayName(q.peer)} has something for you';
    }
    if (q is Code) return 'Do both codes match?';
    final t = model.transfer;
    if (t != null) {
      // With a pasted or scanned code there is no name to show.
      final unnamed = t.sending && t.fingerprint == null;
      if (t.finished) {
        if (unnamed) return 'They have it';
        return t.sending ? '${model.displayName(t.peer)} has it' : 'It’s here';
      }
      if (t.paused) return 'Paused';
      if (!t.sending) return 'Coming from ${model.displayName(t.peer)}';
      if (unnamed) return t.started ? 'On its way' : 'Connecting';
      final peer = model.displayName(t.peer);
      return t.started ? 'On its way to $peer' : 'Reaching $peer';
    }
    final reaching = model.reachingDevice;
    if (reaching != null) return 'Reaching ${reaching.name}';
    if (_codeOpen) return 'Scan to connect';
    if (model.receiveMode) return 'Ready to receive';
    if (model.name == null) return 'Starting…';
    return model.picked.isEmpty ? 'What are you sending?' : 'Tap who gets it';
  }

  /// The device circles and how each one looks now.
  List<Node> get _nodes {
    final devices = model.devices;
    final q = model.question;
    final t = model.transfer;
    final String? peer = q?.peer ?? t?.peer ?? model.reachingDevice?.name;
    final unnamed =
        q == null && t != null && t.sending && t.fingerprint == null;
    if (peer == null || unnamed) {
      return [
        for (final d in devices)
          Node(
            d,
            d.address == null && !model.receiveMode ? Look.faded : Look.normal,
          ),
      ];
    }
    bool isPeer(Device d) => t?.fingerprint != null
        ? d.fingerprint == t!.fingerprint
        : d.isCalled(peer);
    final look = (t?.finished ?? false) ? Look.done : Look.active;
    final match = devices.where(isPeer).firstOrNull;
    return [
      // The other side may not have been found by a search here.
      if (match == null) Node(Device(peer, '', address: ''), look),
      for (final d in devices) Node(d, d == match ? look : Look.faded),
    ];
  }

  Widget _stage(bool wide) {
    if (_codeOpen && model.transfer == null && model.question == null) {
      return _qr();
    }
    final nodes = _nodes;
    if (nodes.isEmpty) {
      return Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Pulse(palette),
              const SizedBox(height: 16),
              Text(
                'Looking nearby…',
                style: display(18, palette.onBackground, 700),
              ),
              const SizedBox(height: 4),
              Text(
                'Open NearWire on the other device,\non the same Wi-Fi.',
                textAlign: TextAlign.center,
                style: body(14, palette.onBackground),
              ),
            ],
          ),
        ),
      );
    }
    final t = model.transfer;
    return wide
        ? Branches(
            nodes,
            palette,
            onTap: _tap,
            onLongPress: _options,
            progress: t?.fraction ?? 0,
            sending: t?.sending ?? true,
          )
        : Fan(
            nodes,
            palette,
            onTap: _tap,
            onLongPress: _options,
            progress: t?.fraction ?? 0,
            sending: t?.sending ?? true,
          );
  }

  Widget _qr() => Center(
    child: LayoutBuilder(
      builder: (context, box) {
        final side = min(280.0, min(box.maxWidth - 48, box.maxHeight - 16));
        return Container(
          width: max(0, side),
          height: max(0, side),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(32),
          ),
          child: _ticket == null
              ? Center(
                  child: Text(
                    'Connect to a network first.',
                    textAlign: TextAlign.center,
                    style: body(14, ink),
                  ),
                )
              : QrImageView(data: _ticket!, padding: EdgeInsets.zero),
        );
      },
    ),
  );

  Widget _title(String text, [String? note]) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(text, style: display(24, palette.onSheet)),
      if (note != null) ...[
        const SizedBox(height: 6),
        Text(note, style: body(14, palette.muted)),
      ],
    ],
  );

  Widget _two(Widget left, Widget right) => Row(
    children: [
      Expanded(child: left),
      const SizedBox(width: 12),
      Expanded(child: right),
    ],
  );

  /// Android's public folder, as its Files app names it.
  String get _savedIn => (model.saveTo ?? '').replaceFirst(
    '/storage/emulated/0/Download/',
    'Downloads/',
  );

  Widget _offer(Offer offer) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              describe(offer.names, offer.count),
              overflow: TextOverflow.ellipsis,
              style: display(18, palette.onSheet, 700),
            ),
          ),
          Text(size(offer.total), style: body(14, palette.muted)),
        ],
      ),
      const SizedBox(height: 10),
      // Names only: nothing has reached this device yet. A single file's
      // name is already the title.
      for (final name in offer.names.take(offer.count == 1 ? 0 : 3))
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: body(14, palette.muted),
        ),
      if (offer.count > 3)
        Text('+${offer.count - 3} more', style: body(14, palette.muted, 700)),
      const SizedBox(height: 20),
      _two(
        BigButton(
          'Decline',
          palette,
          quiet: true,
          onTap: () => model.answer(offer, false),
        ),
        BigButton('Accept', palette, onTap: () => model.answer(offer, true)),
      ),
    ],
  );

  Widget _compare(Code q) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Center(
        child: Text(
          '${q.code.substring(0, 3)} ${q.code.substring(3)}',
          style: display(48, palette.onSheet),
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'Check that ${model.displayName(q.peer)} shows the same number. '
        'You only do this once.',
        textAlign: TextAlign.center,
        style: body(14, palette.muted),
      ),
      const SizedBox(height: 20),
      _two(
        BigButton(
          'No',
          palette,
          quiet: true,
          onTap: () => model.answer(q, false),
        ),
        BigButton('Same code', palette, onTap: () => model.answer(q, true)),
      ),
    ],
  );

  Widget _progress(Transfer t) {
    if (t.finished) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _title(
            '${t.what} ${t.sending ? 'sent' : 'received'}',
            t.sending
                ? '${size(t.total)}, checked and complete.'
                : '${size(t.total)}, checked. Saved in $_savedIn.',
          ),
          const SizedBox(height: 24),
          BigButton(
            t.sending ? 'Send something else' : 'Done',
            palette,
            onTap: model.done,
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '${(t.fraction * 100).floor()}%',
              style: display(56, palette.onSheet),
            ),
            const Spacer(),
            Text(
              '${size(t.done)} of ${size(t.total)}',
              style: body(14, palette.muted),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: t.fraction),
            duration: gentle,
            curve: smooth,
            builder: (_, value, _) => LinearProgressIndicator(
              value: t.started ? value : null,
              minHeight: 8,
              color: palette.dark ? evening : wire,
              backgroundColor: palette.soft,
            ),
          ),
        ),
        const SizedBox(height: 24),
        if (t.sending)
          _two(
            BigButton('Cancel', palette, quiet: true, onTap: model.cancel),
            BigButton(
              t.paused ? 'Resume' : 'Pause',
              palette,
              onTap: t.started ? model.togglePause : null,
            ),
          )
        else
          BigButton('Cancel', palette, quiet: true, onTap: model.cancel),
      ],
    );
  }

  Widget _code() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _title(
        'When search can’t find it',
        'Scan or paste this on the other device. Both still need to reach each '
            'other: same Wi-Fi or hotspot. Show it only to devices you trust.',
      ),
      const SizedBox(height: 18),
      if (_phone) ...[
        BigButton(
          'Scan their code',
          palette,
          icon: Icons.qr_code_scanner,
          onTap: _scan,
        ),
        const SizedBox(height: 10),
      ],
      _two(
        BigButton(
          'Paste theirs',
          palette,
          quiet: true,
          onTap: () async => _useTheirCode(
            await _prompt('Paste their code', 'nearwire://pair?…'),
          ),
        ),
        BigButton(
          'Copy mine',
          palette,
          quiet: true,
          onTap: _ticket == null
              ? null
              : () {
                  Clipboard.setData(ClipboardData(text: _ticket!));
                  model.onNotice?.call('Code copied');
                },
        ),
      ),
      const SizedBox(height: 10),
      _two(
        BigButton(
          'By address',
          palette,
          quiet: true,
          onTap: () async {
            final address = await _prompt(
              model.address == null
                  ? 'Their address'
                  : 'Their address (yours is ${model.address})',
              '192.168.1.5:47100',
            );
            if (address == null || address.trim().isEmpty) return;
            _closeCode();
            model.pairByAddress(address);
          },
        ),
        BigButton('Back', palette, quiet: true, onTap: _closeCode),
      ),
    ],
  );

  Widget _received() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Press(
        onTap: model.name == null ? null : _editProfile,
        scale: 0.98,
        child: _title(
          'You show up as ${model.name ?? '…'}',
          model.address == null
              ? 'Not visible. Check the network, then tap Receive again.'
              : 'Nothing is saved until you accept. Tap to change your name.',
        ),
      ),
      if (model.received.isNotEmpty) ...[
        const SizedBox(height: 14),
        Text(
          'Received · $_savedIn',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: body(12, palette.muted, 700),
        ),
        for (final path in model.received.take(3))
          Text(
            path,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: body(14, palette.onSheet),
          ),
      ],
      const SizedBox(height: 20),
      _toggle(),
    ],
  );

  Widget _toggle() => SendReceive(
    palette,
    receive: model.receiveMode,
    onChanged: (receive) {
      if (receive && model.address == null) model.listen();
      model.showReceive(receive);
    },
  );

  Widget _ready() {
    final items = model.picked;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (items.isEmpty) ...[
          _title(
            'Pick something',
            _desktop
                ? 'Or drop files anywhere on this window.'
                : 'Photos, videos, any file.',
          ),
          const SizedBox(height: 16),
          if (_desktop)
            _two(
              BigButton(
                'Files',
                palette,
                quiet: true,
                icon: Icons.add,
                onTap: _pickFiles,
              ),
              BigButton(
                'Folder',
                palette,
                quiet: true,
                icon: Icons.folder_outlined,
                onTap: _pickFolder,
              ),
            )
          else
            BigButton(
              'Choose files',
              palette,
              quiet: true,
              icon: Icons.add,
              onTap: _pickFiles,
            ),
        ] else ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  '${describe(model.pickedPaths)} ready',
                  overflow: TextOverflow.ellipsis,
                  style: display(18, palette.onSheet, 700),
                ),
              ),
              Text(size(model.pickedBytes), style: body(14, palette.muted)),
              TextButton(
                onPressed: model.clear,
                child: Text('Clear', style: body(14, palette.muted, 700)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 68,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final item in items.take(30)) ...[
                  Tile(item, palette, onRemove: () => model.remove(item)),
                  const SizedBox(width: 10),
                ],
                Press(
                  onTap: _pickFiles,
                  scale: 0.9,
                  child: Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      color: palette.soft,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Icon(Icons.add, color: palette.onSheet),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        _toggle(),
      ],
    );
  }

  Widget _card() {
    final q = model.question;
    if (q is Offer) return _offer(q);
    if (q is Code) return _compare(q);
    final t = model.transfer;
    if (t != null) return _progress(t);
    final reaching = model.reachingDevice;
    if (reaching != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _title(
            'Connecting…',
            'The first time, both devices show a code to compare.',
          ),
          const SizedBox(height: 24),
          BigButton('Back', palette, quiet: true, onTap: model.stopReaching),
        ],
      );
    }
    if (_codeOpen) return _code();
    return model.receiveMode ? _received() : _ready();
  }

  /// Changes only when the card shows something else, not as it updates.
  String get _state {
    final q = model.question;
    if (q != null) return 'question ${q.id}';
    final t = model.transfer;
    if (t != null) return t.finished ? 'finished' : 'moving';
    if (model.reaching) return 'reaching';
    if (_codeOpen) return 'code';
    if (model.receiveMode) return 'receive';
    return model.picked.isEmpty ? 'empty' : 'ready';
  }

  Widget _animatedCard() => AnimatedSize(
    duration: gentle,
    curve: smooth,
    alignment: Alignment.topCenter,
    child: Swap(
      child: KeyedSubtree(key: ValueKey(_state), child: _card()),
    ),
  );

  Widget _animatedStage(bool wide) {
    final qr = _codeOpen && model.transfer == null && model.question == null;
    final who = [for (final n in _nodes) n.device.fingerprint].join(',');
    return Swap(
      fill: true,
      rise: 0.03,
      child: KeyedSubtree(
        key: ValueKey(qr ? 'qr' : 'devices $who'),
        child: _stage(wide),
      ),
    );
  }

  Widget _animatedHeadline(double points) => SizedBox(
    width: double.infinity,
    child: Swap(
      rise: 0.18,
      alignment: Alignment.topLeft,
      child: Text(
        _headline,
        key: ValueKey(_headline),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: display(points, palette.onBackground),
      ),
    ),
  );

  Widget _header() => Row(
    children: [
      Logo(palette),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          'NearWire',
          maxLines: 1,
          overflow: TextOverflow.fade,
          softWrap: false,
          style: display(20, palette.onBackground),
        ),
      ),
      Me(
        model.avatar,
        palette,
        onTap: model.name == null || model.busy ? null : _editProfile,
      ),
      const SizedBox(width: 8),
      Pill(
        'Use a code',
        palette,
        icon: Icons.qr_code_2,
        onTap: model.name == null || model.busy
            ? null
            : _codeOpen
            ? _closeCode
            : _openCode,
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 600),
      color: palette.background,
      child: Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 760;
            return wide ? _wide(box) : _narrow(box);
          },
        ),
      ),
    );
  }

  Widget _narrow(BoxConstraints box) {
    final inset = MediaQuery.paddingOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(22, inset.top + 16, 22, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _header(),
              const SizedBox(height: 22),
              _animatedHeadline(34),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _animatedStage(false),
          ),
        ),
        Container(
          constraints: BoxConstraints(maxHeight: box.maxHeight * 0.52),
          decoration: BoxDecoration(
            color: palette.sheet,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(36)),
          ),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(22, 24, 22, 20 + inset.bottom),
            child: _animatedCard(),
          ),
        ),
      ],
    );
  }

  Widget _wide(BoxConstraints box) => Padding(
    padding: const EdgeInsets.fromLTRB(44, 32, 44, 32),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(),
        const SizedBox(height: 24),
        _animatedHeadline(box.maxWidth >= 1000 ? 56 : 42),
        const SizedBox(height: 16),
        Expanded(
          child: Row(
            children: [
              SizedBox(
                width: 380,
                child: Center(
                  child: Container(
                    decoration: BoxDecoration(
                      color: palette.sheet,
                      borderRadius: BorderRadius.circular(32),
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: _animatedCard(),
                    ),
                  ),
                ),
              ),
              Expanded(child: _animatedStage(true)),
            ],
          ),
        ),
      ],
    ),
  );
}

/// A slow ring while nothing has been found yet.
class _Pulse extends StatefulWidget {
  const _Pulse(this.palette);
  final Palette palette;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  )..repeat();

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 120,
    child: AnimatedBuilder(
      animation: _turn,
      builder: (context, _) => Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 72 + 48 * _turn.value,
            height: 72 + 48 * _turn.value,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.palette.circle.withValues(
                alpha: 0.6 * (1 - _turn.value),
              ),
            ),
          ),
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.palette.circle,
            ),
            child: Icon(Icons.wifi, color: widget.palette.onBackground),
          ),
        ],
      ),
    ),
  );
}
