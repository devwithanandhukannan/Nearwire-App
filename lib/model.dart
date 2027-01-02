// What the app knows and does. No widgets here, so it can be tested with a
// stand-in for the engine.

import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'engine.dart' show EngineError;
import 'meter.dart';
import 'settings.dart';

export 'format.dart';

typedef Command =
    Map<String, dynamic> Function(String cmd, [Map<String, dynamic> args]);

const _imageTypes = {'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic'};

String baseName(String path) => path.split(RegExp(r'[/\\]')).last;

String extension(String path) {
  final name = baseName(path);
  final dot = name.lastIndexOf('.');
  return dot <= 0 ? '' : name.substring(dot + 1).toLowerCase();
}

bool isImage(String path) => _imageTypes.contains(extension(path));

/// A guess from a device's name, for ones that do not say what they are.
DeviceKind guessKind(String name) {
  final n = name.toLowerCase();
  if (n.contains('ipad')) return DeviceKind.ipad;
  if (n.contains('iphone')) return DeviceKind.iphone;
  if (RegExp(r'tablet|\btab\b|sm-[tx]\d').hasMatch(n)) return DeviceKind.tablet;
  if (n.contains('mac')) return DeviceKind.mac;
  if (RegExp(r'windows|desktop-|\bpc\b|-pc').hasMatch(n)) {
    return DeviceKind.windows;
  }
  if (RegExp(r'linux|ubuntu|fedora|debian').hasMatch(n)) {
    return DeviceKind.linux;
  }
  if (n.contains('laptop') || n.contains('book')) return DeviceKind.laptop;
  return DeviceKind.android;
}

class Device {
  const Device(
    this.name,
    this.fingerprint, {
    this.address,
    this.paired = false,
    this.picture,
    this.pinnedName,
  });

  final String name;
  final String fingerprint;

  /// Null when the device is paired but not seen on this network now.
  final String? address;
  final bool paired;

  /// Its [packPicture], when it says.
  final int? picture;

  /// The name saved when pairing, if the device has since been renamed.
  final String? pinnedName;

  /// Whether the engine could mean this device by [peer].
  bool isCalled(String peer) => name == peer || pinnedName == peer;

  DeviceKind get kind => unpackPicture(picture).kind ?? guessKind(name);

  /// Its emoji, or one that stays the same for this device.
  String get emoji =>
      avatarFor(unpackPicture(picture).avatar) ??
      avatars[fingerprint.codeUnits.fold(0, (a, b) => a + b) % avatars.length];
}

/// Starts the path of a file Android has opened for the app: then its number
/// and its name. The engine takes it over and answers with a [_held] path.
const openFile = 'fd:';
const _held = 'held:';

class Picked {
  const Picked(this.path, this.bytes, {this.folder = false});
  final String path;
  final int bytes;
  final bool folder;

  String get name => baseName(path);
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

/// One transfer in progress.
class Job {
  Job({
    required this.sending,
    required this.peer,
    required this.names,
    required this.count,
    required int total,
    this.fingerprint,
    this.picked = const [],
    this.number,
    this.id,
    double prior = 0,
  }) : meter = Meter(total, count, prior);

  final Meter meter;
  final bool sending;
  final String peer;
  final String? fingerprint;
  final List<String> names;
  final int count;

  /// What was chosen, when sending.
  final List<Picked> picked;

  /// The engine's number for an outgoing transfer.
  final int? number;

  /// The engine's identifier, for an incoming one.
  String? id;

  /// Names the transfer for the interface.
  final int serial = _serials++;
  static int _serials = 0;

  int done = 0;
  bool started = false;

  /// The next report says where the transfer starts from, not what has moved.
  bool starting = false;

  /// Paused by the user.
  bool paused = false;

  /// The connection dropped; the engine is trying again.
  bool lost = false;

  /// Relative paths of received files.
  final List<String> saved = [];

  int get total => meter.total;
  bool get waiting => sending && !started;
  double get fraction => total == 0 ? 0 : (done / total).clamp(0, 1).toDouble();
  String get title => count > 1
      ? '${names.first} and ${count - 1} more'
      : names.firstOrNull ?? 'Files';
}

/// Things that happened which the interface reacts to.
sealed class Happening {}

/// A question needs an answer.
class Asked extends Happening {
  Asked(this.question);
  final Question question;
}

/// A transfer ended well.
class Finished extends Happening {
  Finished(this.job);
  final Job job;
}

/// Something to tell the user, and what to do about it.
class Told extends Happening {
  Told(this.title, [this.text = '', this.bad = true]);
  final String title;
  final String text;
  final bool bad;
}

class Model extends ChangeNotifier {
  Model(this._command, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final Command _command;
  final DateTime Function() _clock;

  void Function(Happening)? onEvent;
  void Function()? onHistory;

  /// A received file, relative to [saveTo].
  void Function(String path)? onSaved;

  /// Newest first.
  final List<Record> history = [];

  /// Counts up whenever the files on disk may have changed.
  int libraryVersion = 0;

  String? name;
  int? picture;

  /// Set on macOS, where a blocked network has its own fix.
  bool macOS = false;
  String? saveTo;
  String? address;
  final List<Picked> picked = [];
  final List<Question> questions = [];

  /// Transfers in progress, oldest first.
  final List<Job> jobs = [];

  /// Speeds over the last few seconds, newest last, for the graph.
  final List<double> samples = [];

  /// Speeds per device from earlier transfers, by fingerprint.
  Map<String, double> speeds = {};

  final Map<String, (Device, int)> _found = {};
  List<Device> _paired = [];

  /// Devices connected to by typing their address, by fingerprint. Kept while
  /// the app runs: the search may not see them, or may see an address that
  /// cannot be reached.
  final Map<String, String> _direct = {};
  String? _dialled;

  /// Set when connecting by address worked, for the app to take up.
  String? reached;

  /// The device being paired with, if any.
  Device? connecting;

  /// What to send as soon as it has paired.
  bool _sendWhenPaired = false;

  /// Accepted offers that have not started moving yet.
  final List<Offer> _accepted = [];

  /// Finished searches, to know when "nothing nearby" means something.
  int searches = 0;
  bool _searching = false;

  Question? get question => questions.firstOrNull;
  bool get busy => jobs.isNotEmpty;

  /// The best speed seen in any transfer, in bytes per second. Stopped ones
  /// count too: they moved just as fast while they ran.
  double get fastest => [
    for (final j in jobs) j.meter.peak,
    // Too short for a peak. Under half a second an average means little.
    for (final r in history)
      r.peak > 0 ? r.peak : (r.seconds >= .5 ? r.average : 0.0),
  ].fold(0, max);
  int get pickedBytes => picked.fold(0, (sum, p) => sum + p.bytes);
  Job? jobFor(String fingerprint) =>
      jobs.where((j) => j.fingerprint == fingerprint).firstOrNull;

  Device _withPin(Device d) => Device(
    d.name,
    d.fingerprint,
    address: d.address,
    paired: isPaired(d.fingerprint),
    picture: d.picture,
    pinnedName: _pinned(d.fingerprint),
  );

  /// Devices seen on this network now.
  List<Device> get nearby => [
    for (final (d, _) in _found.values) _withPin(_atDialled(d)),
    for (final p in _paired)
      if (!_found.containsKey(p.fingerprint) &&
          _direct.containsKey(p.fingerprint))
        _atDialled(p),
  ]..sort((a, b) => a.name.compareTo(b.name));

  Device _atDialled(Device d) {
    final address = _direct[d.fingerprint];
    if (address == null) return d;
    return Device(
      d.name,
      d.fingerprint,
      address: address,
      paired: d.paired,
      picture: d.picture,
      pinnedName: d.pinnedName,
    );
  }

  /// Paired devices, seen or not.
  List<Device> get paired => _paired;

  /// Devices seen now, then paired ones that are not.
  List<Device> get devices => [
    ...nearby,
    for (final p in _paired)
      if (!_found.containsKey(p.fingerprint)) p,
  ];

  bool isPaired(String fingerprint) =>
      _paired.any((p) => p.fingerprint == fingerprint);

  String? _pinned(String fingerprint) => _paired
      .where((p) => p.fingerprint == fingerprint)
      .map((p) => p.name)
      .firstOrNull;

  /// The device the engine means by [peer].
  Device? deviceCalled(String peer) =>
      devices.where((d) => d.isCalled(peer)).firstOrNull;

  /// What a device calls itself now, given the name the engine knows it by.
  String displayName(String peer) => deviceCalled(peer)?.name ?? peer;

  void _tell(String title, [String text = '', bool bad = true]) =>
      onEvent?.call(Told(title, text, bad));

  Map<String, dynamic>? run(
    String cmd, [
    Map<String, dynamic> args = const {},
  ]) {
    try {
      return _command(cmd, args);
    } on EngineError catch (e) {
      final (title, text) = _explain(e.message);
      _tell(title, text);
      return null;
    }
  }

  void start(String home, String deviceName, String saveFolder, [int? shown]) {
    picture = shown;
    final info = run('start', {
      'home': home,
      'name': deviceName,
      'avatar': ?shown,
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
  bool setProfile(String newName, int shown) {
    if (newName == name && shown == picture) return true;
    if (busy) {
      _tell('Not changed yet', 'Wait for the transfer to finish.');
      return false;
    }
    final info = run('profile', {'name': newName, 'avatar': shown});
    if (info == null) return false;
    name = info['name'] as String;
    picture = shown;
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

  /// Free and total bytes where files are saved.
  ({int free, int total})? get space {
    if (saveTo == null) return null;
    try {
      final result = _command('space', {'dir': saveTo});
      final free = result['free'] as int?;
      return free == null
          ? null
          : (free: free, total: result['total'] as int? ?? 0);
    } on EngineError {
      // The folder may not exist yet. Not worth a message.
      return null;
    }
  }

  void add(Iterable<Picked> items) {
    for (final item in items) {
      if (picked.any((p) => p.path == item.path)) continue;
      picked.add(item);
    }
    notifyListeners();
  }

  Future<void> addPaths(Iterable<String> paths) async {
    final items = <Picked>[];
    for (final path in paths) {
      if (path.startsWith(openFile)) {
        final cut = path.indexOf('/');
        final held = run('hold', {
          'fd': int.parse(path.substring(openFile.length, cut)),
          'name': path.substring(cut + 1),
        });
        if (held != null) items.add(Picked(held['path'], held['bytes']));
        continue;
      }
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
        _tell('Couldn’t read that', '${baseName(path)} was not added.');
      }
    }
    add(items);
  }

  /// Closes an open file nobody needs here. A transfer keeps its own hold.
  void _letGo(Picked item) {
    if (item.path.startsWith(_held)) run('release', {'path': item.path});
  }

  void remove(Picked item) {
    if (picked.remove(item)) _letGo(item);
    notifyListeners();
  }

  /// Pairs with a device: both people compare a code. Then, if [thenSend],
  /// the chosen files go.
  void connect(Device device, {bool thenSend = false}) {
    if (device.paired || device.address == null) return;
    connecting = device;
    _sendWhenPaired = thenSend;
    if (run('pair', {'address': device.address}) == null) connecting = null;
    notifyListeners();
  }

  void stopConnecting() {
    connecting = null;
    notifyListeners();
  }

  /// Sends the chosen files to a paired device, or pairs first.
  void sendTo(Device device) {
    if (picked.isEmpty || jobFor(device.fingerprint) != null) return;
    if (!device.paired) return connect(device, thenSend: true);
    _send(device.name, device.fingerprint, {
      'fingerprint': device.fingerprint,
      'address': ?device.address,
    });
  }

  void sendWithTicket(String ticket) {
    if (picked.isEmpty) return;
    _send('the other device', null, {'ticket': ticket.trim()});
  }

  void _send(String peer, String? fingerprint, Map<String, dynamic> target) {
    final sending = List.of(picked);
    final result = run('send', {
      ...target,
      'files': [for (final p in sending) p.path],
    });
    if (result == null) return;
    if (jobs.isEmpty) samples.clear();
    jobs.add(
      Job(
        sending: true,
        peer: peer,
        fingerprint: fingerprint,
        names: [for (final p in sending) p.name],
        count: sending.length,
        total: sending.fold(0, (sum, p) => sum + p.bytes),
        picked: sending,
        number: result['job'] as int?,
        prior: speeds[fingerprint] ?? 0,
      ),
    );
    notifyListeners();
  }

  void pairByAddress(String text) {
    final address = text.trim();
    _dialled = run('pair', {'address': address}) == null ? null : address;
  }

  void forget(Device device) {
    run('forget', {'name': device.pinnedName ?? device.name});
    refreshPeers();
  }

  /// Only the sending side can pause.
  void togglePause(Job job) {
    if (!job.sending || !job.started) return;
    job.paused = !job.paused;
    run(job.paused ? 'pause' : 'resume', {'job': job.number});
    notifyListeners();
  }

  void cancel(Job job) {
    run('cancel', {if (job.sending) 'job': job.number});
    // A stopped incoming transfer may have no connection left to report back.
    if (!job.sending && (job.lost || job.paused)) _end(job, ok: false);
    notifyListeners();
  }

  void answer(Question q, bool yes) {
    questions.remove(q);
    if (yes && q is Offer) _accepted.add(q);
    if (!yes && q is Code) connecting = null;
    run('answer', {'id': q.id, 'yes': yes});
    notifyListeners();
  }

  /// Moves the meters on by [dt] seconds. Called steadily while transferring,
  /// so a stall shows as a stall.
  void tick(double dt) {
    if (jobs.isEmpty) return;
    var speed = 0.0;
    for (final j in jobs) {
      if (!j.started || j.paused) continue;
      j.meter.add(max(0, j.done - j.meter.done), dt);
      speed += j.meter.now;
    }
    samples.add(speed);
    if (samples.length > 80) samples.removeAt(0);
    notifyListeners();
  }

  void handle(Map<String, dynamic> e) {
    switch (e['type']) {
      case 'found':
        _searching = false;
        searches++;
        final seen = <String>{};
        for (final d in e['devices'] as List) {
          seen.add(d['fingerprint']);
          _found[d['fingerprint']] = (
            Device(
              d['name'],
              d['fingerprint'],
              address: d['address'],
              picture: d['avatar'],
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
        onEvent?.call(Asked(offer));
      case 'code':
        final code = Code(e['id'], e['peer'], e['code']);
        questions.add(code);
        onEvent?.call(Asked(code));
      case 'answered':
        questions.removeWhere((q) => q.id == e['id']);
      case 'state':
        _state(e);
      case 'progress':
        final job = _jobOf(e);
        if (job == null) break;
        job.started = true;
        if (job.lost) _back(job);
        // Bytes arriving means the sender has carried on.
        if (!job.sending) job.paused = false;
        if ((e['total'] as int) > 0) job.meter.total = e['total'];
        if (job.starting) job.meter.skip(max(0, e['done'] - job.done));
        job.starting = false;
        job.done = e['done'];
      case 'saved':
        final path = e['path'] as String;
        _jobOf(e)?.saved.add(path);
        libraryVersion++;
        onSaved?.call(path);
      case 'paired':
        _tell('Paired', 'With ${e['name']}.', false);
        refreshPeers();
        final dialled = _dialled;
        final peer = _paired.where((p) => p.name == e['name']).lastOrNull;
        if (dialled != null && connecting == null && peer != null) {
          _direct[peer.fingerprint] = dialled;
          reached = peer.fingerprint;
          _dialled = null;
        }
        final next = connecting;
        if (next != null && isPaired(next.fingerprint)) {
          connecting = null;
          if (_sendWhenPaired) sendTo(_withPin(next));
        }
      case 'sent':
        final job = jobs.where((j) => j.number == e['job']).firstOrNull;
        if (job != null) _end(job, ok: e['state'] == 'completed');
        if (e['state'] != 'completed') _tell('Cancelled', '', false);
      case 'failed':
        final job = jobs.where((j) => j.number == e['job']).firstOrNull;
        if (e['job'] == null) connecting = _dialled = null;
        if (job != null) _end(job, ok: false);
        final (title, text) = _explain(e['message']);
        _tell(title, text);
      case 'problem':
        _searching = false;
        // While sending, the engine reports why it is retrying.
        final job = jobs.where((j) => j.number == e['job']).firstOrNull;
        if (job == null) {
          final (title, text) = _explain(e['message']);
          _tell(title, text);
        } else if (!job.lost) {
          job.lost = true;
          final (title, text) = _explain(e['message']);
          _tell(
            title.startsWith('Not enough') ? title : 'Connection lost',
            title.startsWith('Not enough') ? text : 'Trying again.',
          );
        }
    }
    notifyListeners();
  }

  void _back(Job job) {
    job.lost = false;
    _tell('Transfer resumed', 'It carries on where it stopped.', false);
  }

  /// The transfer an engine event belongs to, creating an incoming one.
  Job? _jobOf(Map<String, dynamic> e) {
    final number = e['job'];
    if (number != null) {
      return jobs.where((j) => j.number == number).firstOrNull;
    }
    final id = e['id'] as String?;
    final known = jobs.where((j) => !j.sending && j.id == id).firstOrNull;
    if (known != null) return known;
    final total = e['total'] as int?;
    final offer =
        _accepted.where((o) => o.total == total).firstOrNull ??
        _accepted.firstOrNull;
    _accepted.remove(offer);
    if (jobs.isEmpty) samples.clear();
    final peer = offer?.peer ?? 'a paired device';
    final device = deviceCalled(peer);
    final job = Job(
      sending: false,
      peer: peer,
      fingerprint: device?.fingerprint,
      names: offer?.names ?? const ['Files'],
      count: offer?.count ?? 1,
      total: offer?.total ?? total ?? 0,
      id: id,
      prior: speeds[device?.fingerprint] ?? 0,
    );
    jobs.add(job);
    return job;
  }

  void _state(Map<String, dynamic> e) {
    final state = e['state'] as String;
    if (e['job'] == null && state == 'ready') return;
    // Cancelling something already gone must not bring it back.
    if (e['job'] == null &&
        (state == 'cancelled' || state == 'completed') &&
        !jobs.any((j) => j.id == e['id']) &&
        _accepted.isEmpty) {
      return;
    }
    final job = _jobOf(e);
    if (job == null) return;
    switch (state) {
      case 'sending':
        job.started = true;
        job.starting = true;
        job.paused = false;
        if (job.lost) _back(job);
      case 'paused':
        job.started = true;
        // Not asked for here, so the connection has gone.
        if (!job.paused) {
          if (job.sending) {
            job.lost = true;
          } else {
            job.paused = true;
          }
        }
      // The sender's end is reported by 'sent'.
      case 'completed' when !job.sending:
        job.done = job.total;
        _end(job, ok: true);
        libraryVersion++;
      case 'cancelled' when !job.sending:
        _end(job, ok: false);
        _tell('Cancelled', '', false);
    }
  }

  void _end(Job job, {required bool ok}) {
    if (!jobs.remove(job)) return;
    // The last reports may not have reached the meter yet.
    if (ok) {
      job.done = job.total;
      job.meter.add(
        max(0, job.total - job.meter.done),
        job.meter.seconds == 0 ? .1 : .001,
      );
      if (job.fingerprint != null && job.meter.seconds > .5) {
        speeds[job.fingerprint!] = job.meter.average;
      }
      // Only what went; anything added meanwhile stays for next time.
      if (job.sending) {
        picked.where(job.picked.contains).toList().forEach(remove);
      }
    }
    final device = deviceCalled(job.peer);
    history.insert(
      0,
      Record(
        sending: job.sending,
        peer: device?.name ?? job.peer,
        names: job.names.take(5).toList(),
        count: job.count,
        bytes: ok ? job.total : job.done,
        when: _clock(),
        ok: ok,
        seconds: job.meter.seconds,
        average: job.meter.average,
        peak: job.meter.peak,
        picture: device?.picture,
      ),
    );
    if (history.length > 200) history.removeLast();
    onHistory?.call();
    if (ok) onEvent?.call(Finished(job));
  }

  /// Forgets past transfers. The files themselves stay.
  void clearHistory() {
    history.clear();
    onHistory?.call();
    notifyListeners();
  }

  /// Says what happened and what to do next.
  (String, String) _explain(String error) {
    final lower = error.toLowerCase();
    if (lower.contains('disk full') || lower.contains('diskfull')) {
      return (
        'Not enough space',
        'Free some space on the receiving device, then send again.',
      );
    }
    if (lower.contains('rejected')) {
      return ('Declined', 'They did not accept the files.');
    }
    if (macOS && lower.contains('no route to host')) {
      return (
        'macOS is blocking this',
        'Allow NearWire in System Settings, Privacy & Security, Local Network.',
      );
    }
    if (lower.contains('timed out') ||
        lower.contains('no route to host') ||
        lower.contains('unreachable') ||
        lower.contains('reset by peer') ||
        lower.contains('broken pipe') ||
        lower.contains('refused')) {
      return (
        'Couldn’t reach them',
        'Keep NearWire open on both, on the same Wi-Fi.',
      );
    }
    if (lower.contains('pairing')) {
      return ('Not connected', 'Try again and compare the code.');
    }
    if (lower.contains('identity key')) {
      return (
        'This device has changed',
        'Forget it in Settings, then pair again.',
      );
    }
    return ('That didn’t work', error);
  }
}
