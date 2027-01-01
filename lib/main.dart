import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'engine.dart' as engine;

void main() => runApp(const NearwireApp());

class NearwireApp extends StatelessWidget {
  const NearwireApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Nearwire',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: Colors.indigo),
    darkTheme: ThemeData(
      colorSchemeSeed: Colors.indigo,
      brightness: Brightness.dark,
    ),
    home: const Home(),
  );
}

class Device {
  Device(this.name, this.fingerprint, {this.address, this.paired = false});
  final String name;
  final String fingerprint;
  final String? address;
  final bool paired;
}

String size(int bytes) {
  if (bytes >= 1 << 30) return '${(bytes / (1 << 30)).toStringAsFixed(2)} GB';
  if (bytes >= 1 << 20) return '${(bytes / (1 << 20)).toStringAsFixed(1)} MB';
  return '${(bytes / 1024).ceil()} KB';
}

const _android = MethodChannel('nearwire/device');
final _desktop = Platform.isMacOS || Platform.isWindows || Platform.isLinux;

Future<Directory> _saveFolder() async {
  if (Platform.isAndroid) {
    // The public Downloads folder, so other apps can open what arrives.
    final public = Directory('/storage/emulated/0/Download/Nearwire');
    try {
      await public.create(recursive: true);
      final probe = File('${public.path}/.probe');
      await probe.writeAsString('');
      await probe.delete();
      return public;
    } on FileSystemException {
      return (await getExternalStorageDirectory())!;
    }
  }
  if (Platform.isIOS) return getApplicationDocumentsDirectory();
  final downloads = await getDownloadsDirectory();
  return Directory('${downloads!.path}${Platform.pathSeparator}Nearwire');
}

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  Timer? _timer;
  String? _name;
  String? _saveTo;
  String? _address;
  String? _status;
  double? _progress;
  bool _busy = false;
  bool _searching = false;
  List<Device> _found = [];
  List<Device> _paired = [];
  final List<String> _saved = [];
  final Map<int, BuildContext> _questions = {};

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      var name = Platform.localHostname.replaceAll('.local', '');
      if (Platform.isAndroid) {
        name = await _android.invokeMethod<String>('start') ?? name;
      }
      final home = await getApplicationSupportDirectory();
      _saveTo = (await _saveFolder()).path;
      final info = engine.command('start', {'home': home.path, 'name': name});
      _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
        for (var e = engine.nextEvent(); e != null; e = engine.nextEvent()) {
          _handle(e);
        }
      });
      setState(() => _name = info['name'] as String);
      _receive(true);
      _refreshPeers();
      _search();
    } catch (e) {
      setState(() => _status = 'Could not start: $e');
    }
  }

  Map<String, dynamic>? _run(
    String cmd, [
    Map<String, dynamic> args = const {},
  ]) {
    try {
      return engine.command(cmd, args);
    } on engine.EngineError catch (e) {
      _toast(e.message);
      return null;
    }
  }

  void _toast(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  void _receive(bool on) {
    if (!on) {
      _run('stop');
      setState(() => _address = null);
      return;
    }
    final result = _run('receive', {'dir': _saveTo});
    setState(() => _address = result?['address'] as String?);
  }

  void _refreshPeers() {
    final result = _run('peers');
    if (result == null) return;
    setState(() {
      _paired = [
        for (final p in result['peers'] as List)
          Device(p['name'], p['fingerprint'], paired: true),
      ];
    });
  }

  void _search() {
    setState(() => _searching = true);
    _run('discover');
  }

  void _handle(Map<String, dynamic> e) {
    switch (e['type']) {
      case 'found':
        setState(() {
          _searching = false;
          _found = [
            for (final d in e['devices'] as List)
              Device(
                d['name'],
                d['fingerprint'],
                address: d['address'],
                paired: d['paired'],
              ),
          ];
        });
      case 'approve':
        final files = [
          for (final f in e['files'] as List)
            '${f['path']}  (${size(f['size'])})',
        ];
        final more = (e['count'] as int) - files.length;
        _ask(
          e['id'],
          '${e['peer']} wants to send ${e['count']} file(s), ${size(e['total'])}',
          [...files, if (more > 0) '… and $more more'].join('\n'),
          'Accept',
        );
      case 'code':
        final code = e['code'] as String;
        _ask(
          e['id'],
          'Pairing with ${e['peer']}',
          '${code.substring(0, 3)} ${code.substring(3)}\n\n'
              'Confirm only if the other device shows the same code.',
          'Same code',
        );
      case 'answered':
        // The engine stopped waiting: close the question if it is still open.
        final dialog = _questions.remove(e['id']);
        if (dialog != null && dialog.mounted) Navigator.of(dialog).pop();
      case 'state':
        setState(() {
          final state = e['state'] as String;
          _busy = state == 'sending' || state == 'paused' || state == 'ready';
          _status = '${state[0].toUpperCase()}${state.substring(1)}';
          if (!_busy) _progress = null;
        });
      case 'progress':
        setState(() {
          final done = e['done'] as int, total = e['total'] as int;
          _progress = total == 0 ? 1 : done / total;
          _status = '${size(done)} of ${size(total)}';
        });
      case 'saved':
        if (Platform.isAndroid) {
          _android.invokeMethod<void>('scan', '$_saveTo/${e['path']}');
        }
        setState(() => _saved.insert(0, e['path']));
      case 'paired':
        _toast('Paired with ${e['name']}');
        _refreshPeers();
        _search();
      case 'sent':
        setState(() {
          _busy = false;
          _progress = null;
          _status = e['state'] == 'completed' ? 'Sent' : 'Cancelled';
        });
      case 'failed':
        setState(() {
          _busy = false;
          _progress = null;
          _status = e['message'];
        });
        _toast(e['message']);
      case 'problem':
        setState(() => _status = e['message']);
    }
  }

  Future<void> _ask(int id, String title, String body, String yes) async {
    final answer = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) {
        _questions[id] = dialog;
        return AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(child: Text(body)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Reject'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(yes),
            ),
          ],
        );
      },
    );
    _questions.remove(id);
    _run('answer', {'id': id, 'yes': answer ?? false});
  }

  Future<String?> _prompt(String title, String hint) {
    final text = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: text,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
          onSubmitted: (value) => Navigator.pop(dialog, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, text.text),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _send(Map<String, dynamic> target, {bool folder = false}) async {
    final List<String> paths;
    if (folder) {
      final chosen = await FilePicker.getDirectoryPath();
      paths = [?chosen];
    } else {
      final picked = await FilePicker.pickFiles();
      paths = [for (final f in picked) ?f.path];
    }
    if (paths.isEmpty || !mounted) return;
    setState(() {
      _busy = true;
      _status = 'Connecting…';
    });
    if (_run('send', {...target, 'files': paths}) == null) {
      setState(() => _busy = false);
    }
  }

  Future<void> _addByAddress() async {
    final address = await _prompt('Pair by address', '192.168.1.5:47100');
    if (address != null && address.isNotEmpty) {
      _run('pair', {'address': address.trim()});
    }
  }

  Future<void> _useTicket() async {
    final ticket = await _prompt('Paste a pairing ticket', 'nearwire://pair?…');
    if (ticket != null && ticket.isNotEmpty) await _send({'ticket': ticket});
  }

  Future<void> _showTicket() async {
    final ticket = _run('ticket')?['ticket'] as String?;
    if (ticket == null) return;
    await showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Pairing ticket'),
        content: SelectableText(
          '$ticket\n\nWorks once, for 5 minutes. Only give it to your own device.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: ticket));
              Navigator.pop(dialog);
            },
            child: const Text('Copy'),
          ),
        ],
      ),
    );
  }

  Widget _device(Device device) => ListTile(
    leading: Icon(device.paired ? Icons.devices : Icons.device_unknown),
    title: Text(device.name),
    subtitle: Text(device.address ?? 'Paired · not seen on this network'),
    trailing: Wrap(
      spacing: 4,
      children: [
        if (!device.paired)
          FilledButton.tonal(
            onPressed: () => _run('pair', {'address': device.address}),
            child: const Text('Pair'),
          )
        else ...[
          if (_desktop)
            IconButton(
              tooltip: 'Send a folder',
              icon: const Icon(Icons.folder),
              onPressed: _busy ? null : () => _send(_target(device), folder: true),
            ),
          FilledButton(
            onPressed: _busy ? null : () => _send(_target(device)),
            child: const Text('Send'),
          ),
          IconButton(
            tooltip: 'Forget this device',
            icon: const Icon(Icons.link_off),
            onPressed: () {
              _run('forget', {'name': device.name});
              _refreshPeers();
              _search();
            },
          ),
        ],
      ],
    ),
  );

  Map<String, dynamic> _target(Device d) => {
    'fingerprint': d.fingerprint,
    'address': ?d.address,
  };

  /// Paired devices (with their address if seen now), then new ones.
  List<Device> get _devices => [
    for (final p in _paired)
      Device(
        p.name,
        p.fingerprint,
        paired: true,
        address: _found
            .where((f) => f.fingerprint == p.fingerprint)
            .map((f) => f.address)
            .firstOrNull,
      ),
    for (final f in _found)
      if (!_paired.any((p) => p.fingerprint == f.fingerprint)) f,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Nearwire')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: Text('Receive as ${_name ?? '…'}'),
                      subtitle: Text(
                        _address == null
                            ? 'Off'
                            : '$_address\nSaving to $_saveTo',
                      ),
                      value: _address != null,
                      onChanged: _name == null ? null : _receive,
                    ),
                    if (_address != null)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _showTicket,
                          child: const Text('Show pairing ticket'),
                        ),
                      ),
                  ],
                ),
              ),
              if (_status != null)
                Card(
                  child: ListTile(
                    title: Text(_status!),
                    subtitle: _progress == null
                        ? null
                        : LinearProgressIndicator(value: _progress),
                    trailing: _busy
                        ? TextButton(
                            onPressed: () => _run('cancel'),
                            child: const Text('Cancel'),
                          )
                        : null,
                  ),
                ),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      title: Text('Devices', style: theme.textTheme.titleMedium),
                      trailing: _searching
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : IconButton(
                              tooltip: 'Search again',
                              icon: const Icon(Icons.refresh),
                              onPressed: _name == null ? null : _search,
                            ),
                    ),
                    if (_devices.isEmpty)
                      const ListTile(
                        subtitle: Text(
                          'Open Nearwire on the other device, on the same Wi-Fi.',
                        ),
                      ),
                    ..._devices.map(_device),
                    OverflowBar(
                      alignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: _name == null ? null : _addByAddress,
                          child: const Text('Pair by address'),
                        ),
                        TextButton(
                          onPressed: _name == null || _busy ? null : _useTicket,
                          child: const Text('Send with a ticket'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_saved.isNotEmpty)
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        title: Text(
                          'Received',
                          style: theme.textTheme.titleMedium,
                        ),
                        subtitle: Text(_saveTo ?? ''),
                      ),
                      for (final path in _saved.take(20))
                        ListTile(dense: true, title: Text(path)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
