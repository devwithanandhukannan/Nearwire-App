import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nearwire/app.dart';
import 'package:nearwire/library.dart';
import 'package:nearwire/meter.dart';
import 'package:nearwire/model.dart';
import 'package:nearwire/settings.dart';
import 'package:nearwire/system.dart';

import 'fakes.dart';

void main() {
  test('sizes, speeds, times and days are readable', () {
    expect(size(512), '1 KB');
    expect(size(0), '0 KB');
    expect(size(5200000), '5.2 MB');
    expect(size(662000000), '662 MB');
    expect(size(3800000000), '3.8 GB');
    expect(rate(3.5e6, bits: false), '3.5');
    expect(rate(102.4e6, bits: false), '102');
    expect(rate(10e6, bits: true), '80');
    expect(clock(.4), 'under 1 s');
    expect(clock(125), '2 min 5 s');
    expect(clock(double.infinity), '–');
    final now = DateTime(2027, 1, 2, 9);
    expect(day(DateTime(2027, 1, 2, 1), now), 'Today');
    expect(day(DateTime(2027, 1, 1, 23), now), 'Yesterday');
    expect(day(DateTime(2026, 12, 29), now), '29 Dec 2026');
  });

  group('the meter', () {
    test('settles on a steady speed and counts time down', () {
      final m = Meter(100000000);
      for (var i = 0; i < 60; i++) {
        m.add(1000000, .1);
      }
      expect(m.now, closeTo(10e6, 1e5));
      expect(m.average, closeTo(10e6, 1));
      expect(m.peak, closeTo(10e6, 1e5));
      expect(m.left, closeTo(4, .7));
      final before = m.left;
      m.add(1000000, .1);
      expect(m.left, lessThan(before));
    });

    test('progress in big steps is not a high peak', () {
      // 36 Mbps in 4 MiB steps, as a real phone reported it: in pairs.
      const step = 4 * 1024 * 1024;
      final m = Meter(1000000000);
      for (var i = 1; i <= 200; i++) {
        m.add(i % 19 == 0 ? step * 2 : 0, .1);
      }
      expect(m.average, closeTo(4.4e6, .4e6));
      expect(m.peak, lessThan(m.average * 1.3));
    });

    test('starts from the last speed to that device', () {
      final m = Meter(100000000, 1, 20e6)..add(100000, .1);
      expect(m.ready, isTrue);
      expect(m.left, closeTo(5, 1));
    });

    test('does not claim to know before it does', () {
      final m = Meter(1000000)..add(10, .1);
      expect(m.ready, isFalse);
    });
  });

  test('the type and icon travel as one number, and old ones still read', () {
    for (final kind in DeviceKind.values) {
      for (var a = 0; a < avatars.length; a++) {
        final n = packPicture(kind, a);
        expect(n, inInclusiveRange(0, 255));
        expect(unpackPicture(n), (kind: kind, avatar: a));
      }
    }
    // An earlier app sent only the icon; the command line sends nothing.
    expect(unpackPicture(3), (kind: null, avatar: 3));
    expect(unpackPicture(null), (kind: null, avatar: null));
    expect(const Device('Asha’s MacBook', 'aa').kind, DeviceKind.mac);
    expect(const Device('x', 'aa', picture: 16 * 3 + 2).emoji, avatars[2]);
    expect(const Device('x', 'aa', picture: 16 * 3 + 2).kind, DeviceKind.linux);
  });

  test('settings and history survive a restart, old ones too', () {
    final dir = Directory.systemTemp.createTempSync('nearwire');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = Store(dir.path);
    final s = Settings()
      ..kind = DeviceKind.ipad
      ..sound = true
      ..speeds['aa'] = 5e6
      ..fresh.add('/s/a')
      ..from['/s/a'] = 'Studio Mac';
    store.saveSettings(s);
    final back = store.loadSettings();
    expect(back.toJson(), s.toJson());
    File('${dir.path}/history.json').writeAsStringSync(
      '[{"sending":true,"peer":"M","what":"2 photos","bytes":3,"when":0,'
      '"ok":true,"seconds":1,"average":3,"peak":3}]',
    );
    expect(store.loadHistory().single.title, '2 photos');
    expect(store.loadHistory().single.peak, 0, reason: 'it was too high');
  });

  test('clearing takes received files only, and can be undone', () async {
    final dir = Directory.systemTemp.createTempSync('nearwire');
    addTearDown(() => dir.deleteSync(recursive: true));
    String at(String name) =>
        [dir.path, ...name.split('/')].join(Platform.pathSeparator);
    for (final name in ['mine.pdf', 'got.jpg', 'Trip/a.jpg', 'Work/b.jpg']) {
      File(at(name))
        ..createSync(recursive: true)
        ..writeAsStringSync(name);
    }
    File(at('Work/notes.txt')).writeAsStringSync('mine');
    final (app, _, services) = fakeApp();
    services.disk = true;
    app.settings
      ..folder = dir.path
      ..fresh.add(at('got.jpg'))
      ..from.addAll({
        for (final n in ['got.jpg', 'Trip/a.jpg', 'Work/b.jpg']) at(n): 'Mac',
      });
    await app.refreshFiles();
    expect(app.received, hasLength(3));
    final (gone, undo) = await app.delete(app.received);
    expect(gone, 3);
    expect(app.files.map((e) => e.name).toSet(), {
      'mine.pdf',
      'Work',
      'notes.txt',
    });
    expect(app.settings.from, isEmpty);
    await undo();
    expect(File(at('Trip/a.jpg')).readAsStringSync(), 'Trip/a.jpg');
    expect(app.received, hasLength(3), reason: 'still known as received');
    expect(app.settings.fresh, {at('got.jpg')});
    app.dispose();
  });

  group('transfers', () {
    test('two devices can be sent to at once', () {
      final (app, engine, _) = fakeApp();
      final model = app.model;
      engine.peers
        ..add({'name': 'A', 'fingerprint': 'aa'})
        ..add({'name': 'B', 'fingerprint': 'bb'});
      model.refreshPeers();
      model.add([const Picked('/tmp/x.pdf', 1000)]);
      model.sendTo(model.devices[0]);
      model.sendTo(model.devices[1]);
      expect(model.jobs.map((j) => j.number), [1, 2]);
      model.handle({'type': 'progress', 'job': 2, 'done': 400, 'total': 1000});
      expect(model.jobs.map((j) => j.done), [0, 400]);
      model.togglePause(model.jobs[1]);
      expect(engine.last('pause'), {'job': 2});
      model.cancel(model.jobs[0]);
      expect(engine.last('cancel'), {'job': 1});
      model.handle({'type': 'sent', 'job': 1, 'state': 'cancelled'});
      expect(model.picked, hasLength(1), reason: 'kept for another try');
      model.handle({'type': 'sent', 'job': 2, 'state': 'completed'});
      expect(model.jobs, isEmpty);
      expect(model.picked, isEmpty);
      expect(model.history.map((r) => (r.peer, r.ok)), [
        ('B', true),
        ('A', false),
      ]);
    });

    test('the fastest speed counts stopped transfers, not resumed bytes', () {
      final (app, engine, _) = fakeApp();
      final model = app.model;
      engine.peers.add({'name': 'A', 'fingerprint': 'aa'});
      model.refreshPeers();
      model.add([const Picked('/tmp/x.mp4', 1000000000)]);
      model.sendTo(model.devices.single);
      void report(int done) => model.handle({
        'type': 'progress',
        'job': 1,
        'done': done,
        'total': 1000000000,
      });
      // 600 MB had arrived in an earlier try.
      model.handle({'type': 'state', 'job': 1, 'id': 'f', 'state': 'sending'});
      report(600000000);
      for (var i = 1; i <= 60; i++) {
        report(600000000 + i * 1000000);
        model.tick(.1);
      }
      expect(model.fastest, closeTo(10e6, 1e5));
      // The connection drops, and 100 MB more turns out to have arrived.
      model.handle({'type': 'problem', 'job': 1, 'message': 'timed out'});
      model.handle({'type': 'state', 'job': 1, 'id': 'f', 'state': 'sending'});
      report(720000000);
      model.tick(.1);
      expect(model.jobs.single.fraction, closeTo(.72, .001));
      expect(model.fastest, closeTo(10e6, 1e5));
      model.cancel(model.jobs.single);
      model.handle({'type': 'sent', 'job': 1, 'state': 'cancelled'});
      expect(model.history.single.ok, isFalse);
      expect(model.history.single.average, closeTo(10e6, 1e6));
      expect(model.fastest, closeTo(10e6, 1e5));
      app.dispose();
    });

    test('a device reached by address can be sent to', () {
      final (app, engine, _) = fakeApp();
      final model = app.model;
      model.pairByAddress(' 10.0.0.9:47100 ');
      engine.peers.add({'name': 'iPhone', 'fingerprint': 'cc'});
      model.handle({'type': 'paired', 'name': 'iPhone'});
      expect(model.nearby.single.address, '10.0.0.9:47100');
      expect(app.link, 'cc');
      // The search may report an address that does not work.
      model.handle(found([('iPhone', 'cc', null)]));
      model.add([const Picked('/tmp/x.pdf', 1000)]);
      app.send();
      expect(engine.last('send')['address'], '10.0.0.9:47100');
      app.dispose();
    });

    test('open files are sent as they are, and closed after', () async {
      final (app, engine, _) = fakeApp();
      final model = app.model;
      engine.peers.add({'name': 'A', 'fingerprint': 'aa'});
      model.refreshPeers();
      await model.addPaths(['fd:57/Film.mp4', 'fd:58/b.jpg']);
      expect(model.picked.map((p) => (p.name, p.bytes)), [
        ('Film.mp4', 500),
        ('b.jpg', 500),
      ]);
      model.remove(model.picked.last);
      expect(engine.last('release'), {'path': 'held:58/b.jpg'});
      model.sendTo(model.devices.single);
      expect(engine.last('send')['files'], ['held:57/Film.mp4']);
      model.handle({'type': 'sent', 'job': 1, 'state': 'cancelled'});
      expect(model.picked, hasLength(1), reason: 'kept for another try');
      model.sendTo(model.devices.single);
      model.handle({'type': 'sent', 'job': 2, 'state': 'completed'});
      expect(engine.last('release'), {'path': 'held:57/Film.mp4'});
      app.dispose();
    });

    test('an accepted offer becomes an incoming transfer', () {
      final (app, _, _) = fakeApp();
      final model = app.model;
      model.handle(offer(7, total: 1000));
      model.answer(model.question!, true);
      model.handle({'type': 'state', 'id': 'f1', 'state': 'ready'});
      model.handle({'type': 'progress', 'id': 'f1', 'done': 10, 'total': 1000});
      final job = model.jobs.single;
      expect((job.sending, job.peer), (false, 'Studio Mac'));
      model.handle({'type': 'saved', 'id': 'f1', 'path': 'a.jpg'});
      model.handle({'type': 'state', 'id': 'f1', 'state': 'completed'});
      expect(model.jobs, isEmpty);
      expect(model.history.single.ok, isTrue);
      // A late report must not bring it back.
      model.handle({'type': 'state', 'id': 'f1', 'state': 'completed'});
      expect(model.jobs, isEmpty);
    });

    test('a lost connection and its return are both said', () {
      final (app, engine, _) = fakeApp();
      final model = app.model;
      engine.peers.add({'name': 'A', 'fingerprint': 'aa'});
      model.refreshPeers();
      model.add([const Picked('/tmp/x.pdf', 1000)]);
      model.sendTo(model.devices.single);
      model.handle({'type': 'progress', 'job': 1, 'done': 100, 'total': 1000});
      model.handle({'type': 'state', 'job': 1, 'state': 'paused'});
      model.handle({'type': 'problem', 'job': 1, 'message': 'timed out'});
      expect(model.jobs.single.lost, isTrue);
      model.handle({'type': 'progress', 'job': 1, 'done': 200, 'total': 1000});
      expect(model.jobs.single.lost, isFalse);
      expect(app.note?.title, 'Transfer resumed');
      app.dispose();
    });

    test('a refusal and a full disk say what to do', () {
      final (app, engine, _) = fakeApp();
      final model = app.model;
      engine.peers.add({'name': 'A', 'fingerprint': 'aa'});
      model.refreshPeers();
      model.add([const Picked('/tmp/x.pdf', 1000)]);
      model.sendTo(model.devices.single);
      model.handle({
        'type': 'failed',
        'job': 1,
        'message': 'peer reported Rejected: rejected',
      });
      expect(app.note?.title, 'Declined');
      expect(model.jobs, isEmpty);
      model.sendTo(model.devices.single);
      model.handle({
        'type': 'problem',
        'job': 2,
        'message': 'disk full on the receiving device',
      });
      expect(app.note?.title, 'Not enough space');
      app.dispose();
    });

    test('a finished transfer buzzes and chimes only if asked', () {
      final (app, _, services) = fakeApp();
      app.settings
        ..vibrate = true
        ..sound = false;
      app.model.handle(offer(1, total: 10));
      expect((services.buzzes, services.chimes), (1, 0));
      app.settings
        ..vibrate = false
        ..sound = true;
      app.model.handle(offer(2, total: 10));
      expect((services.buzzes, services.chimes), (1, 1));
      app.dispose();
    });

    test('off screen, a request becomes a notification', () {
      final (app, _, services) = fakeApp();
      app.away = () => true;
      app.model.handle(offer(1));
      expect(services.alerts, ['Studio Mac wants to share']);
      app.dispose();
    });
  });

  group('the bottom bar', () {
    test('has one job at a time', () async {
      final (app, engine, _) = fakeApp();
      engine.peers.add({'name': 'A', 'fingerprint': 'aa'});
      app.model.refreshPeers();
      expect(app.barMode, BarMode.tabs);
      app.model.add([const Picked('/tmp/x.pdf', 1000)]);
      expect(app.barMode, BarMode.to);
      app.link = 'aa';
      expect(app.barMode, BarMode.ready);
      app.showMenu();
      expect(app.barMode, BarMode.tabs);
      app.go(Section.home);
      app.send();
      expect(app.barMode, BarMode.tabs, reason: 'a transfer runs');
      app.togglePeek();
      expect(app.barMode, BarMode.to);
      app.got = 4;
      expect(app.barMode, BarMode.got);
      app.go(Section.files);
      expect((app.barMode, app.got), (BarMode.tabs, null));
      app.dispose();
    });
  });

  test('received files are marked new and sorted when asked', () async {
    final dir = Directory.systemTemp.createTempSync('nearwire');
    addTearDown(() => dir.deleteSync(recursive: true));
    final (app, _, services) = fakeApp();
    services.disk = true;
    app.settings
      ..folder = dir.path
      ..sort = true;
    File('${dir.path}/a.jpg').writeAsStringSync('x');
    File('${dir.path}/b.pdf').writeAsStringSync('x');
    await app.keep('a.jpg', 'Studio Mac');
    await app.keep('b.pdf', null);
    final photo = join(join(dir.path, 'Photos'), 'a.jpg');
    expect(File(photo).existsSync(), isTrue);
    expect(File(join(dir.path, 'b.pdf')).existsSync(), isTrue);
    expect(app.settings.from[photo], 'Studio Mac');
    expect(app.settings.fresh, hasLength(2));
  });

  test('a file chooser that will not open says so', () async {
    final (app, _, services) = fakeApp();
    services.pickerBroken = true;
    await app.addFiles();
    expect(app.note?.title, contains('chooser'));
    app.dispose();
  });

  test('a second tap on + does not disturb the files being copied', () async {
    final (app, _, services) = fakeApp();
    services.pickGate = Completer<void>();
    final first = app.addFiles();
    await pumpEventQueue();
    await app.addFiles();
    expect(services.picksOpened, 1);
    expect(services.cleared, 1);
    services.pickGate!.complete();
    await first;
    await app.addFiles();
    expect(services.picksOpened, 2, reason: 'free again afterwards');
    app.dispose();
  });

  test('the Mac build may open the file chooser', () {
    for (final name in ['DebugProfile', 'Release']) {
      expect(
        File('macos/Runner/$name.entitlements').readAsStringSync(),
        contains('com.apple.security.files.user-selected.read-write'),
      );
    }
  });

  test('the chime is a sound file of the right length', () {
    final wav = chimeWav();
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(wav.length, 44 + (22050 * .68).round() * 2);
  });

  group('files on disk', () {
    late Directory root;
    String at(String name) => join(root.path, name);

    setUp(() {
      root = Directory.systemTemp.createTempSync('nearwire');
      File(at('holiday.jpg')).writeAsStringSync('12345');
      File(at('report.pdf')).writeAsStringSync('123');
      File(at('.hidden')).writeAsStringSync('no');
      Directory(at('Old')).createSync();
      File(join(at('Old'), 'song.mp3')).writeAsStringSync('1234567');
    });
    tearDown(() => root.deleteSync(recursive: true));

    test('are found, filtered and sorted', () async {
      final all = await scan(root.path);
      expect(foldersIn(all, root.path).map((e) => e.name), ['Old']);
      expect(matching(all, order: Order.largest).map((e) => e.name), [
        'song.mp3',
        'holiday.jpg',
        'report.pdf',
      ]);
      expect(
        matching(all, category: Category.photos).single.name,
        'holiday.jpg',
      );
      expect(matching(all, query: 'SONG').single.name, 'song.mp3');
      expect(
        matching(all, query: 'asha', senders: {at('report.pdf'): 'Asha'}),
        hasLength(1),
      );
      expect(matching(all, until: DateTime(2000)), isEmpty);
      expect(totals(all)[Category.audio], 7);
    });

    test('are renamed and moved without replacing anything', () async {
      Entry entry(List<Entry> all, String name) =>
          all.firstWhere((e) => e.name == name);
      File(join(at('Old'), 'report.pdf')).writeAsStringSync('mine');
      var all = await scan(root.path);
      await move(all.firstWhere((e) => e.path == at('report.pdf')), at('Old'));
      expect(File(join(at('Old'), 'report 2.pdf')).existsSync(), isTrue);
      expect(File(join(at('Old'), 'report.pdf')).readAsStringSync(), 'mine');
      await expectLater(
        rename(entry(all, 'holiday.jpg'), '../escape.jpg'),
        throwsA(isA<FileSystemException>()),
      );
    });

    test('come back after undo, and are not listed while gone', () async {
      final all = await scan(root.path);
      final entry = all.firstWhere((e) => e.name == 'holiday.jpg');
      final where = await trash(entry, root.path);
      expect(
        (await scan(root.path)).any((e) => e.name == 'holiday.jpg'),
        isFalse,
      );
      await restore(entry, where);
      expect(File(at('holiday.jpg')).existsSync(), isTrue);
      await trash(entry, root.path);
      await emptyTrash(root.path);
      expect(Directory(at('.nearwire-trash')).existsSync(), isFalse);
    });
  });
}
