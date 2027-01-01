import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nearwire/app.dart';
import 'package:nearwire/library.dart';
import 'package:nearwire/model.dart';
import 'package:nearwire/motion.dart';
import 'package:nearwire/pages/setup_page.dart';
import 'package:nearwire/pages/shell.dart';
import 'package:nearwire/settings.dart';

import 'fakes.dart';

/// Long enough for the springs to finish. Some things animate for ever, so
/// there is no waiting for everything to stop.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

Future<void> show(WidgetTester tester, Widget child, Size screen) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await settle(tester);
}

Future<void> shell(WidgetTester tester, App app, Size screen) => show(
  tester,
  ListenableBuilder(listenable: app.model, builder: (_, _) => Shell(app)),
  screen,
);

void found(App app) => app.model.handle({
  'type': 'found',
  'devices': [
    {'name': 'Studio Mac', 'fingerprint': 'aa', 'address': '10.0.0.3:47100'},
  ],
});

const phone = Size(390, 800);
const window = Size(1200, 800);

void main() {
  // The real font, so that what fits in the test fits on a device.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await (FontLoader(
      'Inter',
    )..addFont(rootBundle.load('assets/fonts/Inter.ttf'))).load();
  });

  testWidgets('one tap pairs, then sends once the code is accepted', (
    tester,
  ) async {
    final (app, engine, _) = fakeApp();
    await shell(tester, app, phone);
    app.model.add([const Picked('/tmp/report.pdf', 100)]);
    found(app);
    await settle(tester);

    await tester.ensureVisible(find.text('Studio Mac'));
    await settle(tester);
    await tester.tap(find.text('Studio Mac'));
    await settle(tester);
    expect(engine.names.last, 'pair');

    app.model.handle({
      'type': 'code',
      'id': 1,
      'peer': 'Studio Mac',
      'code': '042917',
    });
    await settle(tester);
    expect(find.text('042 917'), findsOneWidget);
    await tester.tap(find.text('Same code'));
    expect(engine.calls.last.$2, {'id': 1, 'yes': true});

    engine.peers.add({'name': 'Studio Mac', 'fingerprint': 'aa'});
    app.model.handle({'type': 'paired', 'name': 'Studio Mac'});
    final send = engine.calls.lastWhere((c) => c.$1 == 'send').$2;
    expect(send['fingerprint'], 'aa');
    expect(send['files'], ['/tmp/report.pdf']);
    app.model.handle({'type': 'sent', 'state': 'completed'});
    await settle(tester);
    expect(find.text('Sent to Studio Mac'), findsOneWidget);
  });

  testWidgets('a refused code sends nothing', (tester) async {
    final (app, engine, _) = fakeApp();
    await shell(tester, app, window);
    app.model.add([const Picked('/tmp/report.pdf', 100)]);
    found(app);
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
    engine.peers.add({'name': 'Studio Mac', 'fingerprint': 'aa'});
    app.model.handle({'type': 'paired', 'name': 'Studio Mac'});
    expect(engine.names, isNot(contains('send')));
  });

  testWidgets('a request can be answered from any page', (tester) async {
    final (app, engine, _) = fakeApp(desktop: true);
    await shell(tester, app, window);
    await tester.tap(find.text('Activity'));
    await settle(tester);
    app.model.handle({
      'type': 'approve',
      'id': 7,
      'peer': 'Studio Mac',
      'files': [
        {'path': 'a.jpg', 'size': 10},
      ],
      'count': 1,
      'total': 1000,
    });
    await settle(tester);
    expect(find.text('Studio Mac wants to send'), findsOneWidget);
    expect(engine.names, isNot(contains('answer')));
    await tester.tap(find.text('Accept'));
    expect(engine.calls.last.$2, {'id': 7, 'yes': true});
    app.model.handle({'type': 'progress', 'done': 500, 'total': 1000});
    await settle(tester);
    expect(find.text('Receiving from Studio Mac'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);
  });

  testWidgets('every page fits a small phone and a wide window', (
    tester,
  ) async {
    for (final screen in const [Size(320, 568), Size(900, 600), window]) {
      final (app, _, services) = fakeApp(desktop: screen.width > 400);
      services.files = [
        Entry('/s/Old', 10, DateTime(2027), folder: true),
        Entry(
          '/s/a very long file name that goes on and on.pdf',
          20,
          DateTime(2027),
        ),
      ];
      await shell(tester, app, screen);
      app.model.handle({
        'type': 'found',
        'devices': [
          for (var i = 0; i < 7; i++)
            {'name': 'Device $i', 'fingerprint': '$i', 'address': 'x'},
        ],
      });
      for (final page in ['Files', 'Activity', 'Settings', 'Send']) {
        await tester.tap(find.text(page).first);
        await settle(tester);
        expect(tester.takeException(), isNull, reason: '$page at $screen');
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('first run goes through setup and remembers it', (tester) async {
    final (app, engine, _) = fakeApp();
    app.settings.setupDone = false;
    await show(
      tester,
      ListenableBuilder(listenable: app, builder: (_, _) => SetupPage(app)),
      phone,
    );
    expect(find.text('Welcome to NearWire'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'Asha');
    await tester.tap(find.text(avatars[1]));
    await settle(tester);
    expect(engine.calls.lastWhere((c) => c.$1 == 'profile').$2, {
      'name': 'Asha',
      'avatar': 1,
    });
    await tester.tap(find.text('Continue'));
    await settle(tester);
    await tester.tap(find.text('Start using NearWire'));
    await settle(tester);
    expect(app.settings.setupDone, isTrue);
    expect((app.settings.name, app.settings.avatar), ('Asha', 1));
  });

  test('a renamed device is forgotten by the name it was paired under', () {
    final (app, engine, _) = fakeApp();
    engine.peers.add({'name': 'Old name', 'fingerprint': 'aa'});
    app.model.refreshPeers();
    app.model.handle({
      'type': 'found',
      'devices': [
        {'name': 'New name', 'fingerprint': 'aa', 'address': 'x'},
      ],
    });
    app.model.forget(app.model.devices.single);
    expect(engine.calls.lastWhere((c) => c.$1 == 'forget').$2, {
      'name': 'Old name',
    });
  });

  testWidgets('the banner appears and leaves by itself', (tester) async {
    final notice = ValueNotifier<Notice?>(null);
    await tester.pumpWidget(
      MaterialApp(home: Stack(children: [Toast(notice)])),
    );
    notice.value = Notice('Paired with Studio Mac');
    await settle(tester);
    expect(find.text('Paired with Studio Mac'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    expect(find.text('Paired with Studio Mac'), findsNothing);
  });
}
