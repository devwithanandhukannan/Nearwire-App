// What the app knows and does. No widgets here, so it can be tested with a
// stand-in for the engine.

import 'dart:io';

import 'package:flutter/foundation.dart';

import 'engine.dart' show EngineError;
import 'meter.dart';
import 'settings.dart' show Record;

typedef Command =
    Map<String, dynamic> Function(String cmd, [Map<String, dynamic> args]);

String size(int bytes) {
  if (bytes >= 1 << 30) return '${(bytes / (1 << 30)).toStringAsFixed(2)} GB';
  if (bytes >= 1 << 20) return '${(bytes / (1 << 20)).toStringAsFixed(1)} MB';
  return '${(bytes / 1024).ceil()} KB';
}

const _imageTypes = {'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic'};

String baseName(String path) => path.split(RegExp(r'[/\\]')).last;

String extension(String path) {
  final name = baseName(path);
  final dot = name.lastIndexOf('.');
  return dot <= 0 ? '' : name.substring(dot + 1).toLowerCase();
}

bool isImage(String path) => _imageTypes.contains(extension(path));

/// "3 photos", "2 files", or the name of a single file.
String describe(List<String> paths, [int? count]) {
  final n = count ?? paths.length;
  if (n == 1 && paths.length == 1) return baseName(paths.first);
  final photos = paths.isNotEmpty && paths.every(isImage);
  return '$n ${photos ? 'photo' : 'file'}${n == 1 ? '' : 's'}';
}

enum Kind { phone, tablet, laptop }

/// A guess from the name, only used to pick an icon.
Kind kindOf(String name) {
  final n = name.toLowerCase();
  if (RegExp(r'ipad|tablet|\btab\b|sm-[tx]\d').hasMatch(n)) return Kind.tablet;
  if (RegExp(
    r'mac|book|desktop|laptop|windows|linux|ubuntu|\bpc\b|-pc',
  ).hasMatch(n)) {
    return Kind.laptop;
  }
  return Kind.phone;
}

class Device {
  const Device(
    this.name,
    this.fingerprint, {
    this.address,
    this.paired = false,
    this.avatar,
    this.pinnedName,
  });

  final String name;
  final String fingerprint;

  /// Null when the device is paired but not seen on this network now.
  final String? address;
  final bool paired;
  final int? avatar;

  /// The name saved when pairing, if the device has since been renamed.
  final String? pinnedName;

  /// Whether the engine could mean this device by [peer].
  bool isCalled(String peer) => name == peer || pinnedName == peer;
}

class Picked {
  const Picked(this.path, this.bytes, {this.folder = false});
  final String path;
  final int bytes;
  final bool folder;
}

/// A question the engine is waiting on.
sealed class Question {
  Question(this.id, this.peer);
  final int id;
  final String peer;
}

class Offer extends Question {
  Offer(super.id, super.peer, this.names, this.count, this.total);
  final List<String> names;
  final int count;
  final int total;
}

class Code extends Question {
  Code(super.id, super.peer, this.code);
  final String code;
}

class Transfer {
  Transfer({
    required this.sending,
    required this.peer,
    required this.what,
    this.fingerprint,
    this.total = 0,
    DateTime Function()? clock,
  }) : meter = Meter(clock: clock);

  final Meter meter;

  final bool sending;
  final String peer;
  final String what;
  final String? fingerprint;
  int done = 0;
  int total;
  bool started = false;
  bool paused = false;
  bool finished = false;

  double get fraction => finished
      ? 1
      : total == 0
      ? 0
      : (done / total).clamp(0, 1).toDouble();
}

/// Something worth telling the user about even if they are looking elsewhere.
enum Alert { request, done, failed }

class Model extends ChangeNotifier {
  Model(this._command, {this.onNotice, this.onSaved, this.clock});

  final Command _command;
  final DateTime Function()? clock;

  void Function(Alert kind, String title, String body)? onAlert;
  void Function()? onHistory;

  /// Newest first.
  final List<Record> history = [];

  /// Counts up whenever the files on disk may have changed.
  int libraryVersion = 0;

  /// A short message for the user.
  void Function(String message)? onNotice;

  /// A received file, relative to [saveTo].
  void Function(String path)? onSaved;

  String? name;
  int? avatar;

  /// Set on macOS, where a blocked network has its own fix.
  bool macOS = false;
  String? saveTo;
  String? address;
  final List<Picked> picked = [];
  final List<String> received = [];
  final List<Question> questions = [];
  Transfer? transfer;

  final Map<String, (Device, int)> _found = {};
  List<Device> _paired = [];
  Device? _pairingThenSend;
  Offer? _accepted;
  bool _searching = false;
  List<Picked> _sending = [];

  Question? get question => questions.firstOrNull;
  bool get busy => transfer != null && !transfer!.finished;
  bool get reaching => _pairingThenSend != null;
  Device? get reachingDevice => _pairingThenSend;
  List<String> get pickedPaths => [for (final p in picked) p.path];
  int get pickedBytes => picked.fold(0, (sum, p) => sum + p.bytes);

  /// Devices seen now, then paired ones that are not.
  List<Device> get devices {
    final seen = [
      for (final (d, _) in _found.values)
        Device(
          d.name,
          d.fingerprint,
          address: d.address,
          paired: _isPaired(d.fingerprint),
          avatar: d.avatar,
          pinnedName: _pinned(d.fingerprint),
        ),
    ]..sort((a, b) => a.name.compareTo(b.name));
    return [
      ...seen,
      for (final p in _paired)
        if (!_found.containsKey(p.fingerprint)) p,
    ];
  }

  bool _isPaired(String fingerprint) =>
      _paired.any((p) => p.fingerprint == fingerprint);

  String? _pinned(String fingerprint) => _paired
      .where((p) => p.fingerprint == fingerprint)
      .map((p) => p.name)
      .firstOrNull;

  /// What a device calls itself now, given the name the engine knows it by.
  String displayName(String peer) =>
      devices.where((d) => d.isCalled(peer)).firstOrNull?.name ?? peer;

  Map<String, dynamic>? run(
    String cmd, [
    Map<String, dynamic> args = const {},
  ]) {
    try {
      return _command(cmd, args);
    } on EngineError catch (e) {
      onNotice?.call(e.message);
      return null;
    }
  }

  void start(
    String home,
    String deviceName,
    String saveFolder, [
    int? picture,
  ]) {
    avatar = picture;
    final info = run('start', {
      'home': home,
      'name': deviceName,
      'avatar': ?picture,
    });
    if (info == null) return;
    name = info['name'] as String;
    saveTo = saveFolder;
    listen();
    refreshPeers();
    search();
    notifyListeners();
  }

  /// Changes what others see. Returns false if it cannot be done right now.
  bool setProfile(String newName, int? picture) {
    if (busy) {
      onNotice?.call('Wait for the transfer to finish');
      return false;
    }
    final info = run('profile', {'name': newName, 'avatar': ?picture});
    if (info == null) return false;
    name = info['name'] as String;
    avatar = picture;
    listen();
    return true;
  }

  /// Makes this device visible. Nothing is saved without an Accept.
  void listen() {
    address = run('receive', {'dir': saveTo})?['address'] as String?;
    notifyListeners();
  }

  void search() {
    if (name == null || _searching) return;
    _searching = run('discover') != null;
  }

  void refreshPeers() {
    final result = run('peers');
    if (result == null) return;
    _paired = [
      for (final p in result['peers'] as List)
        Device(p['name'], p['fingerprint'], paired: true),
    ];
    notifyListeners();
  }

  /// Where received files go from now on.
  void setFolder(String folder) {
    saveTo = folder;
    listen();
    libraryVersion++;
    notifyListeners();
  }

  int? get freeSpace => run('space', {'dir': saveTo})?['free'] as int?;

  void clearHistory() {
    history.clear();
    onHistory?.call();
    notifyListeners();
  }

  void add(Iterable<Picked> items) {
    for (final item in items) {
      if (picked.any((p) => p.path == item.path)) continue;
      picked.add(item);
    }
    if (transfer?.finished ?? false) transfer = null;
    notifyListeners();
  }

  Future<void> addPaths(Iterable<String> paths) async {
    final items = <Picked>[];
    for (final path in paths) {
      try {
        if (await FileSystemEntity.isDirectory(path)) {
          var bytes = 0;
          await for (final e in Directory(
            path,
          ).list(recursive: true, followLinks: false)) {
            if (e is File) bytes += await e.length();
          }
          items.add(Picked(path, bytes, folder: true));
        } else {
          items.add(Picked(path, await File(path).length()));
        }
      } on FileSystemException {
        onNotice?.call('Could not read ${baseName(path)}');
      }
    }
    add(items);
  }

  void remove(Picked item) {
    picked.remove(item);
    notifyListeners();
  }

  void clear() {
    picked.clear();
    notifyListeners();
  }

  /// Ends the "sent" or "received" screen.
  void done() {
    transfer = null;
    notifyListeners();
  }

  /// One tap: pairs first if needed (both sides compare a code), then sends.
  void sendTo(Device device) {
    if (picked.isEmpty || busy || reaching) return;
    if (device.paired) {
      _send(device.name, device.fingerprint, {
        'fingerprint': device.fingerprint,
        'address': ?device.address,
      });
    } else if (device.address != null) {
      _pairingThenSend = device;
      if (run('pair', {'address': device.address}) == null) {
        _pairingThenSend = null;
      }
      notifyListeners();
    }
  }

  void sendWithTicket(String ticket) {
    if (picked.isEmpty || busy) return;
    _send('the other device', null, {'ticket': ticket.trim()});
  }

  void _send(String peer, String? fingerprint, Map<String, dynamic> target) {
    _sending = List.of(picked);
    transfer = Transfer(
      sending: true,
      peer: peer,
      fingerprint: fingerprint,
      what: describe(pickedPaths),
      total: pickedBytes,
      clock: clock,
    );
    if (run('send', {...target, 'files': pickedPaths}) == null) transfer = null;
    notifyListeners();
  }

  void pairByAddress(String address) =>
      run('pair', {'address': address.trim()});

  void stopReaching() {
    _pairingThenSend = null;
    notifyListeners();
  }

  void forget(Device device) {
    run('forget', {'name': device.pinnedName ?? device.name});
    refreshPeers();
  }

  void togglePause() {
    final t = transfer;
    if (t == null || !t.sending) return;
    t.paused = !t.paused;
    if (t.paused) t.meter.pause();
    run(t.paused ? 'pause' : 'resume');
    notifyListeners();
  }

  void cancel() {
    run('cancel');
    // A paused incoming transfer has no connection left to report back.
    final t = transfer;
    if (t != null && !t.sending && t.paused) transfer = null;
    notifyListeners();
  }

  void answer(Question q, bool yes) {
    questions.remove(q);
    if (yes && q is Offer) _accepted = q;
    if (!yes && q is Code) _pairingThenSend = null;
    run('answer', {'id': q.id, 'yes': yes});
    notifyListeners();
  }

  void handle(Map<String, dynamic> e) {
    switch (e['type']) {
      case 'found':
        _searching = false;
        final seen = <String>{};
        for (final d in e['devices'] as List) {
          seen.add(d['fingerprint']);
          _found[d['fingerprint']] = (
            Device(
              d['name'],
              d['fingerprint'],
              address: d['address'],
              avatar: d['avatar'],
            ),
            0,
          );
        }
        // One missed search is normal on Wi-Fi; drop after three.
        for (final key in _found.keys.toList()) {
          if (seen.contains(key)) continue;
          final (device, misses) = _found[key]!;
          if (misses >= 2) {
            _found.remove(key);
          } else {
            _found[key] = (device, misses + 1);
          }
        }
      case 'approve':
        final offer = Offer(
          e['id'],
          e['peer'],
          [for (final f in e['files'] as List) f['path'] as String],
          e['count'],
          e['total'],
        );
        questions.add(offer);
        onAlert?.call(
          Alert.request,
          '${displayName(offer.peer)} wants to send',
          '${describe(offer.names, offer.count)} · ${size(offer.total)}',
        );
      case 'code':
        questions.add(Code(e['id'], e['peer'], e['code']));
        onAlert?.call(
          Alert.request,
          'Pair with ${e['peer']}?',
          'Open NearWire and compare the code.',
        );
      case 'answered':
        questions.removeWhere((q) => q.id == e['id']);
      case 'state':
        _state(e['state']);
      case 'progress':
        final t = _current();
        t.started = true;
        t.done = e['done'];
        t.total = e['total'];
        t.meter.add(t.done);
      case 'saved':
        received.insert(0, e['path']);
        libraryVersion++;
        onSaved?.call(e['path']);
      case 'paired':
        onNotice?.call('Paired with ${e['name']}');
        refreshPeers();
        final next = _pairingThenSend;
        if (next != null && _isPaired(next.fingerprint)) {
          _pairingThenSend = null;
          sendTo(
            Device(
              next.name,
              next.fingerprint,
              address: next.address,
              paired: true,
            ),
          );
        }
      case 'sent':
        if (e['state'] == 'completed') {
          final t = transfer;
          if (t != null) {
            t.finished = true;
            _record(t, ok: true);
          }
          // Only what went; anything added meanwhile stays for next time.
          picked.removeWhere(_sending.contains);
        } else {
          if (transfer != null) _record(transfer!, ok: false);
          transfer = null;
          onNotice?.call('Cancelled');
        }
      case 'failed':
        _pairingThenSend = null;
        if (transfer?.sending ?? false) {
          _record(transfer!, ok: false);
          transfer = null;
        }
        onNotice?.call(_explain(e['message']));
        onAlert?.call(Alert.failed, 'Not sent', _explain(e['message']));
      case 'problem':
        _searching = false;
        onNotice?.call(e['message']);
    }
    notifyListeners();
  }

  void _record(Transfer t, {required bool ok}) {
    final peer = displayName(t.peer);
    history.insert(
      0,
      Record(
        sending: t.sending,
        peer: peer,
        what: t.what,
        bytes: ok ? t.total : t.done,
        when: (clock ?? DateTime.now)(),
        ok: ok,
        seconds: t.meter.active.inMilliseconds / 1000,
        average: t.meter.average,
        peak: t.meter.peak,
      ),
    );
    if (history.length > 200) history.removeLast();
    onHistory?.call();
    if (ok) {
      onAlert?.call(
        Alert.done,
        t.sending ? 'Sent to $peer' : 'Received from $peer',
        '${t.what} · ${size(t.total)}',
      );
    }
  }

  /// Says what to do, where the engine only says what happened.
  String _explain(String error) {
    final lower = error.toLowerCase();
    if (macOS && lower.contains('no route to host')) {
      return 'macOS is blocking this. Allow NearWire in System Settings → '
          'Privacy & Security → Local Network.';
    }
    if (lower.contains('timed out') ||
        lower.contains('no route to host') ||
        lower.contains('refused')) {
      return 'Couldn’t reach them. Keep NearWire open on both, '
          'on the same Wi-Fi.';
    }
    return error;
  }

  /// The transfer an engine event belongs to, creating the incoming one.
  Transfer _current() {
    final t = transfer;
    if (t != null && !t.finished) return t;
    final offer = _accepted;
    return transfer = Transfer(
      sending: false,
      peer: offer?.peer ?? 'a paired device',
      what: offer == null ? 'Files' : describe(offer.names, offer.count),
      total: offer?.total ?? 0,
      clock: clock,
    );
  }

  void _state(String state) {
    // The sender's end is reported by 'sent'.
    if (transfer?.sending ?? false) {
      if (state == 'sending') transfer!.started = true;
      if (state == 'paused') transfer!.paused = true;
      if (state == 'sending') transfer!.paused = false;
      return;
    }
    switch (state) {
      case 'completed':
        final t = _current();
        if (!t.finished) {
          t.finished = true;
          _record(t, ok: true);
        }
        libraryVersion++;
        _accepted = null;
      case 'cancelled':
        if (transfer != null) _record(transfer!, ok: false);
        transfer = null;
        _accepted = null;
        onNotice?.call('Cancelled');
      default:
        final t = _current();
        t.started = true;
        t.paused = state == 'paused';
        if (t.paused) t.meter.pause();
    }
  }
}
