import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nearwire/library.dart';
import 'package:nearwire/meter.dart';
import 'package:nearwire/model.dart';
import 'package:nearwire/settings.dart';

import 'fakes.dart';

void main() {
  test('sizes, names and speeds are readable', () {
    expect(size(512), '1 KB');
    expect(size(5 << 20), '5.0 MB');
    expect(size(3 << 30), '3.00 GB');
    expect(describe(['/a/x.jpg', r'C:\b\y.PNG']), '2 photos');
    expect(describe(['/a/notes.pdf']), 'notes.pdf');
    expect(kindOf('Anandhus-MacBook-Air'), Kind.laptop);
    expect(speed(3.5 * (1 << 20)), '3.5 MB/s');
    expect(duration(const Duration(seconds: 125)), '2 min 5 s');
  });

  group('time remaining', () {
    test('a steady speed gives a steady estimate', () {
      final clock = Clock();
      final meter = Meter(clock: clock.call);
      for (var i = 0; i <= 50; i++) {
        meter.add(i * 100000);
        clock.tick(100);
      }
      expect(meter.current, closeTo(1000000, 1000));
      expect(meter.average, closeTo(1000000, 1000));
      expect(meter.remaining(15000000)!.inSeconds, closeTo(10, 1));
    });

    test('says nothing before there is enough to go on', () {
      final clock = Clock();
      final meter = Meter(clock: clock.call)..add(0);
      clock.tick(100);
      meter.add(500);
      expect(meter.remaining(1000000), isNull);
    });

    test('a slowdown raises the estimate, a pause does not', () {
      final clock = Clock();
      final meter = Meter(clock: clock.call);
      var done = 0;
      void run(int perTick, int ticks) {
        for (var i = 0; i < ticks; i++) {
          meter.add(done += perTick);
          clock.tick(100);
        }
      }

      run(100000, 50);
      final before = meter.remaining(done + 10000000)!;
      run(10000, 80);
      expect(meter.remaining(done + 10000000)!, greaterThan(before * 2));
      expect(meter.peak, closeTo(1000000, 1000));

      final average = meter.average;
      meter.pause();
      clock.tick(60000);
      meter.add(done);
      expect(meter.average, closeTo(average, 1));
    });
  });

  test('a finished transfer goes into the history with its speed', () {
    final clock = Clock();
    final (app, _, _) = fakeApp(clock: clock);
    final model = app.model;
    model.add([const Picked('/tmp/a.zip', 4000000)]);
    model.sendTo(studio);
    for (var i = 0; i <= 40; i++) {
      model.handle({'type': 'progress', 'done': i * 100000, 'total': 4000000});
      clock.tick(100);
    }
    model.handle({'type': 'sent', 'state': 'completed'});
    final record = model.history.single;
    expect(
      (record.ok, record.sending, record.peer),
      (true, true, 'Studio Mac'),
    );
    expect(record.average, closeTo(1000000, 5000));
    expect(Record.fromJson(record.toJson()).toJson(), record.toJson());
  });

  test('settings survive being saved, and older profiles are read', () {
    final home = Directory.systemTemp.createTempSync('nearwire');
    addTearDown(() => home.deleteSync(recursive: true));
    File(
      '${home.path}/profile.json',
    ).writeAsStringSync('{"name":"Asha","avatar":2}');
    final store = Store(home.path);
    final settings = store.loadSettings();
    expect(
      (settings.name, settings.avatar, settings.setupDone),
      ('Asha', 2, false),
    );
    settings
      ..appearance = Appearance.dark
      ..setupDone = true;
    store.saveSettings(settings);
    expect(store.loadSettings().toJson(), settings.toJson());
    expect(store.loadHistory(), isEmpty);
  });

  group('files', () {
    late Directory root;
    String at(String name) => join(root.path, name);

    setUp(() {
      root = Directory.systemTemp.createTempSync('nearwire');
      File(at('holiday.jpg')).writeAsBytesSync(List.filled(30, 1));
      File(at('report.pdf')).writeAsBytesSync(List.filled(20, 1));
      File(at('.hidden')).writeAsStringSync('x');
      Directory(at('Old')).createSync();
      File(join(at('Old'), 'song.mp3')).writeAsBytesSync(List.filled(10, 1));
    });
    tearDown(() => root.deleteSync(recursive: true));

    test('are listed, searched and filtered', () async {
      final all = await scan(root.path);
      expect(all.map((e) => e.name), isNot(contains('.hidden')));
      // One level when browsing, everything below when searching.
      expect(browse(all, root.path).map((e) => e.name).first, 'Old');
      expect(browse(all, root.path), hasLength(3));
      expect(browse(all, root.path, query: 'SON').single.name, 'song.mp3');
      expect(
        browse(all, root.path, category: Category.photos).single.name,
        'holiday.jpg',
      );
      expect(
        browse(
          all,
          root.path,
          from: DateTime.now().add(const Duration(days: 1)),
        ),
        isEmpty,
      );
      expect(totals(all)[Category.audio], 10);
      expect(all.firstWhere((e) => e.folder).bytes, 10);
    });

    test('are moved and renamed without replacing anything', () async {
      File(join(at('Old'), 'report.pdf')).writeAsStringSync('keep me');
      var all = await scan(root.path);
      Entry named(String path) => all.firstWhere((e) => e.path == path);
      await move(named(at('report.pdf')), at('Old'));
      expect(File(join(at('Old'), 'report.pdf')).readAsStringSync(), 'keep me');
      expect(File(join(at('Old'), 'report 2.pdf')).lengthSync(), 20);

      all = await scan(root.path);
      await expectLater(
        move(named(at('Old')), at('Old')),
        completes,
        reason: 'onto itself does nothing',
      );
      await expectLater(
        rename(named(at('holiday.jpg')), '../out.jpg'),
        throwsA(isA<FileSystemException>()),
      );
      await expectLater(
        createFolder(root.path, '..'),
        throwsA(isA<FileSystemException>()),
      );
    });

    test('can be sorted into folders by type', () async {
      expect(await tidy(await scan(root.path), root.path), 2);
      expect(File(join(at('Photos'), 'holiday.jpg')).existsSync(), isTrue);
      expect(File(join(at('Documents'), 'report.pdf')).existsSync(), isTrue);
    });
  });

  test('a file chooser that will not open says so', () async {
    final (app, _, services) = fakeApp();
    services.pickerBroken = true;
    await app.addFiles();
    expect(app.banner.value?.message, contains('file chooser'));
  });

  test('the Mac build may open the file chooser', () {
    for (final name in ['DebugProfile', 'Release']) {
      expect(
        File('macos/Runner/$name.entitlements').readAsStringSync(),
        contains('com.apple.security.files.user-selected.read-write'),
      );
    }
  });
}
