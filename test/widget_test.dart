import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nearwire/app.dart';
import 'package:nearwire/library.dart';
import 'package:nearwire/main.dart';
import 'package:nearwire/model.dart';
import 'package:nearwire/settings.dart';
import 'package:nearwire/theme.dart';

import 'fakes.dart';

/// Long enough for the springs to finish. Some things move for ever, so there
/// is no waiting for everything to stop.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> show(
  WidgetTester tester,
  App app,
  Size screen, {
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: themeFor(
        brightness == Brightness.dark ? Palette.night : Palette.light,
      ),
      home: Root(app),
    ),
  );
  await settle(tester);
}

/// Takes the screen down so that no timer is left running.
Future<void> close(WidgetTester tester, App app) async {
  await tester.pumpWidget(const SizedBox());
  app.dispose();
}

const small = Size(360, 740);
const phone = Size(390, 844);
const window = Size(1280, 800);

final mac = ('Studio Mac', 'aa', packPicture(DeviceKind.mac, 3));

void main() {
  // The real font, so that what fits in the test fits on a device.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    fontFamily = 'Inter';
    await (FontLoader(
      'Inter',
    )..addFont(rootBundle.load('assets/fonts/Inter.ttf'))).load();
  });

  testWidgets('tap pairs, the number is compared, Send sends', (tester) async {
    final (app, engine, _) = fakeApp();
    await show(tester, app, phone);
    app.model.handle(found([mac]));
    app.model.add([const Picked('/tmp/report.pdf', 100)]);
    await settle(tester);
    expect(find.text('Who is it for?'), findsOneWidget);

    await tester.tap(find.text('Studio Mac'));
    await settle(tester);
    expect(engine.names, contains('pair'));
    expect(find.text('Connecting'), findsWidgets);

    app.model.handle({
      'type': 'code',
      'id': 1,
      'peer': 'Studio Mac',
      'code': '042917',
    });
    await settle(tester);
    expect(find.text('042 917'), findsOneWidget);
    await tester.tap(find.text('Same number'));
    expect(engine.calls.last.$2, {'id': 1, 'yes': true});

    engine.peers.add({'name': 'Studio Mac', 'fingerprint': 'aa'});
    app.model.handle({'type': 'paired', 'name': 'Studio Mac'});
    await settle(tester);
    expect(find.text('Ready to send'), findsOneWidget);
    expect(engine.names, isNot(contains('send')), reason: 'Send sends');

    await tester.tap(find.text('Send'));
    await settle(tester);
    expect(engine.last('send')['files'], ['/tmp/report.pdf']);
    expect(find.text('Waiting for a yes'), findsOneWidget);
    app.model.handle({'type': 'progress', 'job': 1, 'done': 50, 'total': 100});
    await settle(tester);
    expect(find.text('On its way'), findsOneWidget);
    expect(find.text('Pause'), findsOneWidget);
    app.model.handle({'type': 'sent', 'job': 1, 'state': 'completed'});
    await settle(tester);
    expect(find.text('Sent to Studio Mac'), findsOneWidget);
    await close(tester, app);
  });

  testWidgets('each device is its own button to a screen reader', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final (app, _, _) = fakeApp();
    await show(tester, app, phone);
    app.model.handle(found([mac]));
    await settle(tester);
    final node = tester.getSemantics(
      find.bySemanticsLabel(RegExp('^Studio Mac, Mac')),
    );
    expect(node.rect.height, lessThan(200));
    expect(node.label, startsWith('Studio Mac'));
    handle.dispose();
    await close(tester, app);
  });

  testWidgets('a refused number sends nothing', (tester) async {
    final (app, engine, _) = fakeApp(desktop: true);
    await show(tester, app, window);
    app.model.handle(found([mac]));
    app.model.add([const Picked('/tmp/report.pdf', 100)]);
    await settle(tester);
    await tester.tap(find.text('Studio Mac'));
    app.model.handle({
      'type': 'code',
      'id': 1,
      'peer': 'Studio Mac',
      'code': '111111',
    });
    await settle(tester);
    await tester.tap(find.text('No'));
    expect(engine.calls.last.$2, {'id': 1, 'yes': false});
    expect(engine.names, isNot(contains('send')));
    await close(tester, app);
  });

  testWidgets('a request is answered from any page', (tester) async {
    final (app, engine, services) = fakeApp(desktop: true);
    await show(tester, app, window);
    await tester.tap(find.bySemanticsLabel('Activity'));
    await settle(tester);
    app.model.handle(offer(7, total: 1000000));
    await settle(tester);
    expect(services.forward, 1);
    expect(find.text('Studio Mac wants to share'), findsOneWidget);
    expect(engine.names, isNot(contains('answer')));
    await tester.tap(find.text('Accept'));
    expect(engine.calls.last.$2, {'id': 7, 'yes': true});
    app.model.handle({
      'type': 'progress',
      'id': 'f1',
      'done': 500000,
      'total': 1000000,
    });
    app.model.tick(1);
    await settle(tester);
    expect(find.bySemanticsLabel('Show transfer details'), findsOneWidget);
    // The island says how far, and the bar shows the way back.
    expect(find.text('50%'), findsNWidgets(2));
    await tester.tap(find.bySemanticsLabel('Show the current transfer'));
    await settle(tester);
    expect(find.text('Coming to you'), findsOneWidget);
    expect(find.text('Pause'), findsNothing, reason: 'only a sender pauses');
    await close(tester, app);
  });

  testWidgets('an offer bigger than the free space cannot be accepted', (
    tester,
  ) async {
    final (app, engine, _) = fakeApp();
    engine.free = 1000;
    await show(tester, app, small);
    app.model.handle(offer(7));
    await settle(tester);
    expect(find.textContaining('Not enough space'), findsOneWidget);
    await tester.tap(find.text('Accept'), warnIfMissed: false);
    expect(engine.names, isNot(contains('answer')));
    await close(tester, app);
  });

  testWidgets('files can be chosen and deleted, and activity cleared', (
    tester,
  ) async {
    for (final screen in const [Size(360, 640), window]) {
      final (app, _, services) = fakeApp(desktop: screen.width > 700);
      services.files = [
        Entry('/s/a.pdf', 1000, DateTime(2027)),
        Entry('/s/b.pdf', 2000, DateTime(2027)),
      ];
      app.settings.from['/s/a.pdf'] = 'Mac';
      await show(tester, app, screen);
      app.go(Section.files);
      await settle(tester);
      await tester.tap(find.bySemanticsLabel('Delete files'));
      await settle(tester);
      expect(find.text('1 file, 1 KB'), findsOneWidget);
      await tester.tap(find.text('Choose files'));
      await settle(tester);
      expect(find.text('0 chosen'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Choose all'));
      await settle(tester);
      expect(find.text('2 chosen'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Delete chosen files'));
      await settle(tester);
      expect(find.text('Delete 2 files?'), findsOneWidget);
      await tester.tap(find.text('Keep'));
      await settle(tester);
      expect(app.files, hasLength(2));
      await tester.tap(find.bySemanticsLabel('Stop choosing'));
      await settle(tester);
      await tester.tap(find.text('a.pdf'));
      await settle(tester);
      for (final label in ['Send', 'Move', 'Rename', 'Delete']) {
        expect(find.bySemanticsLabel(label), findsOneWidget);
      }
      await tester.tapAt(const Offset(5, 5));
      await settle(tester);

      app.model.handle(offer(7));
      app.model.answer(app.model.question!, true);
      app.model.handle({'type': 'state', 'id': 'f', 'state': 'completed'});
      app.go(Section.activity);
      await settle(tester);
      await tester.tap(find.bySemanticsLabel('Clear activity'));
      await settle(tester);
      await tester.tap(find.text('Delete'));
      await settle(tester);
      expect(app.model.history, isEmpty);
      expect(tester.takeException(), isNull, reason: '$screen');
      await tester.pump(const Duration(seconds: 10));
    }
  });

  testWidgets('every page and bar state fits, light and dark', (tester) async {
    for (final screen in const [Size(360, 640), phone, window]) {
      for (final brightness in Brightness.values) {
        final (app, engine, services) = fakeApp(desktop: screen.width > 700);
        final root = '/s';
        services.files = [
          Entry('$root/Photos', 10, DateTime(2027), folder: true),
          Entry('$root/Photos/a.heic', 3400000, DateTime(2027)),
          Entry(
            '$root/a very long file name that goes on and on.pdf',
            18200000,
            DateTime(2027),
          ),
        ];
        app.settings.fresh.add('$root/Photos/a.heic');
        engine.peers.add({'name': 'Studio Mac', 'fingerprint': 'aa'});
        app.model.refreshPeers();
        await show(tester, app, screen, brightness: brightness);
        void check(String what) => expect(
          tester.takeException(),
          isNull,
          reason: '$what at $screen ${brightness.name}',
        );
        check('empty home');
        app.model.handle(
          found([
            mac,
            ('A phone with a very long name indeed', 'b', 0),
            ('Office PC', 'c', packPicture(DeviceKind.windows, 7)),
            ('Pixel', 'd', packPicture(DeviceKind.android, 5)),
          ]),
        );
        await settle(tester);
        check('tree of four');
        app.model.add([
          for (var i = 0; i < 9; i++) Picked('/tmp/file$i.mp4', 128000000),
        ]);
        await settle(tester);
        check('who is it for');
        app.link = 'aa';
        app.update();
        await settle(tester);
        check('ready');
        for (final page in Section.values) {
          app.go(page);
          await settle(tester);
          check(page.label);
        }
        app.go(Section.home);
        app.send();
        app.model.handle({
          'type': 'progress',
          'job': 1,
          'done': 500000000,
          'total': 1152000000,
        });
        for (var i = 0; i < 30; i++) {
          app.model.tick(.1);
        }
        await tester.pump(const Duration(seconds: 2));
        await settle(tester);
        check('sharing');
        app.toggleNotch();
        await settle(tester);
        check('open notch');
        app.toggleNotch();
        app.model.handle({'type': 'sent', 'job': 1, 'state': 'completed'});
        await settle(tester);
        app.got = 4;
        app.update();
        await settle(tester);
        check('got');
        app.model.handle(
          offer(3, files: ['A very long album name.mov', 'b.heic', 'c.pdf']),
        );
        await settle(tester);
        check('offer');
        await close(tester, app);
      }
    }
  });

  testWidgets('seven devices still fit', (tester) async {
    final (app, _, _) = fakeApp();
    await show(tester, app, small);
    app.model.handle(
      found([for (var i = 0; i < 7; i++) ('Device $i', '$i', null)]),
    );
    await settle(tester);
    expect(tester.takeException(), isNull);
    await close(tester, app);
  });

  testWidgets('setup has four steps and remembers the choices', (tester) async {
    for (final screen in const [Size(360, 640), window]) {
      final (app, engine, _) = fakeApp();
      app.settings.setupDone = false;
      await show(tester, app, screen);
      expect(find.text('Share with anyone nearby'), findsOneWidget);
      await tester.tap(find.text('Get started'));
      await settle(tester);
      expect(find.text('Pick your icon'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Asha');
      await tester.pump();
      await tester.ensureVisible(find.bySemanticsLabel('Fox'));
      await tester.tap(find.bySemanticsLabel('Fox'));
      await settle(tester);
      expect(engine.last('profile'), {
        'name': 'Asha',
        'avatar': packPicture(DeviceKind.android, 0),
      });
      await tester.ensureVisible(find.bySemanticsLabel('Tablet'));
      await settle(tester);
      await tester.tap(find.bySemanticsLabel('Tablet'));
      await settle(tester);
      await tester.tap(find.text('Continue'));
      await settle(tester);
      expect(find.text('Where should files go?'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await settle(tester);
      expect(find.text('Stay in the loop'), findsOneWidget);
      await tester.tap(find.text('Start sharing'));
      await settle(tester);
      expect(app.settings.setupDone, isTrue);
      expect(
        (app.settings.name, app.settings.avatar, app.settings.kind),
        ('Asha', 0, DeviceKind.tablet),
      );
      expect(tester.takeException(), isNull, reason: 'setup at $screen');
      await close(tester, app);
    }
  });

  testWidgets('the keyboard can reach and press the bar', (tester) async {
    final (app, _, _) = fakeApp(desktop: true);
    await show(tester, app, window);
    for (var i = 0; i < 40 && app.page == Section.home; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      // The code sheet is one of the stops.
      if (find.text('Connect with a code').evaluate().isNotEmpty) {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await settle(tester);
      }
    }
    expect(app.page, isNot(Section.home));
    await close(tester, app);
  });

  testWidgets('reduced motion stops everything that moves', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final (app, _, _) = fakeApp();
    await show(tester, app, phone);
    app.model.handle(found([mac]));
    await tester.pump();
    // With nothing moving, the screen settles by itself.
    await tester.pumpAndSettle();
    await close(tester, app);
  });
}
