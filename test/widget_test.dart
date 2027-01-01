import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nearwire/model.dart';
import 'package:nearwire/motion.dart';
import 'package:nearwire/profile.dart';
import 'package:nearwire/screen.dart';
import 'package:nearwire/theme.dart';
import 'package:nearwire/widgets.dart';

/// Records what the app asks of the engine.
class FakeEngine {
  final List<(String, Map<String, dynamic>)> calls = [];
  final List<Map<String, String>> peers = [];

  Map<String, dynamic> call(
    String cmd, [
    Map<String, dynamic> args = const {},
  ]) {
    calls.add((cmd, args));
    return switch (cmd) {
      'start' => {'name': 'Test phone'},
      'profile' => {'name': args['name']},
      'receive' => {'address': '10.0.0.2:47100'},
      'ticket' => {'ticket': 'nearwire://pair?test'},
      'peers' => {'peers': peers},
      _ => <String, dynamic>{},
    };
  }

  List<String> get names => [for (final (c, _) in calls) c];
}

void main() {
  late FakeEngine fake;
  late Model model;

  // The real fonts, so that what fits in the test fits on a device.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final family in ['Gabarito', 'Figtree']) {
      await (FontLoader(
        family,
      )..addFont(rootBundle.load('assets/fonts/$family.ttf'))).load();
    }
  });

  setUp(() {
    fake = FakeEngine();
    model = Model(fake.call)..start('/tmp/h', 'Test phone', '/tmp/s');
  });

  Future<void> show(WidgetTester tester, Size screen) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: model,
            builder: (_, _) => Screen(model, Palette.at(8)),
          ),
        ),
      ),
    );
  }

  /// Long enough for the springs to finish.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  void found() => model.handle({
    'type': 'found',
    'devices': [
      {'name': 'Studio Mac', 'fingerprint': 'aa', 'address': '10.0.0.3:47100'},
    ],
  });

  test('sizes and names are readable', () {
    expect(size(512), '1 KB');
    expect(size(5 << 20), '5.0 MB');
    expect(size(3 << 30), '3.00 GB');
    expect(describe(['/a/x.jpg', r'C:\b\y.PNG']), '2 photos');
    expect(describe(['/a/notes.pdf']), 'notes.pdf');
    expect(kindOf('Anandhus-MacBook-Air'), Kind.laptop);
    expect(kindOf('SM-M215F'), Kind.phone);
    expect(kindOf('Kitchen tablet'), Kind.tablet);
  });

  testWidgets('one tap pairs, then sends once the code is accepted', (
    tester,
  ) async {
    await show(tester, const Size(390, 780));
    model.add([const Picked('/tmp/report.pdf', 100)]);
    found();
    await settle(tester);
    expect(find.text('Tap who gets it'), findsOneWidget);

    await tester.tap(find.text('Studio Mac'));
    await settle(tester);
    expect(fake.names.last, 'pair');
    expect(fake.names, isNot(contains('send')));

    model.handle({
      'type': 'code',
      'id': 1,
      'peer': 'Studio Mac',
      'code': '042917',
    });
    await settle(tester);
    expect(find.text('042 917'), findsOneWidget);
    await tester.tap(find.text('Same code'));
    expect(fake.calls.last.$2, {'id': 1, 'yes': true});

    fake.peers.add({'name': 'Studio Mac', 'fingerprint': 'aa'});
    model.handle({'type': 'paired', 'name': 'Studio Mac'});
    final send = fake.calls.lastWhere((c) => c.$1 == 'send').$2;
    expect(send['fingerprint'], 'aa');
    expect(send['files'], ['/tmp/report.pdf']);

    model.handle({'type': 'sent', 'state': 'completed'});
    await settle(tester);
    expect(find.text('Studio Mac has it'), findsOneWidget);
  });

  testWidgets('a refused code sends nothing', (tester) async {
    await show(tester, const Size(390, 780));
    model.add([const Picked('/tmp/report.pdf', 100)]);
    found();
    await settle(tester);
    await tester.tap(find.text('Studio Mac'));
    await settle(tester);
    model.handle({
      'type': 'code',
      'id': 1,
      'peer': 'Studio Mac',
      'code': '111111',
    });
    await settle(tester);
    await tester.tap(find.text('No'));
    expect(fake.calls.last.$2, {'id': 1, 'yes': false});

    // Even if that device is paired later, the old files stay here.
    fake.peers.add({'name': 'Studio Mac', 'fingerprint': 'aa'});
    model.handle({'type': 'paired', 'name': 'Studio Mac'});
    expect(fake.names, isNot(contains('send')));
  });

  testWidgets('incoming files wait for an answer, on a wide window too', (
    tester,
  ) async {
    await show(tester, const Size(1100, 720));
    model.handle({
      'type': 'approve',
      'id': 7,
      'peer': 'Studio Mac',
      'files': [
        {'path': 'a.jpg', 'size': 10},
      ],
      'count': 1,
      'total': 10,
    });
    await settle(tester);
    expect(find.text('Studio Mac has something for you'), findsOneWidget);
    expect(fake.names, isNot(contains('answer')));

    await tester.tap(find.text('Accept'));
    expect(fake.calls.last.$2, {'id': 7, 'yes': true});
    model.handle({'type': 'progress', 'done': 5, 'total': 10});
    await settle(tester);
    expect(find.text('Coming from Studio Mac'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    model.handle({'type': 'state', 'state': 'completed'});
    await settle(tester);
    expect(find.text('It’s here'), findsOneWidget);
  });

  test('what was added while sending is kept for next time', () {
    model.add([const Picked('/tmp/a', 1)]);
    model.sendTo(const Device('Studio Mac', 'aa', paired: true));
    model.add([const Picked('/tmp/b', 1)]);
    model.handle({'type': 'sent', 'state': 'completed'});
    expect(model.pickedPaths, ['/tmp/b']);
  });

  testWidgets('fits a small phone with many devices', (tester) async {
    await show(tester, const Size(320, 568));
    model.handle({
      'type': 'found',
      'devices': [
        for (var i = 0; i < 7; i++)
          {'name': 'Device $i', 'fingerprint': '$i', 'address': '10.0.0.$i:1'},
      ],
    });
    await settle(tester);
    model.showReceive(true);
    await settle(tester);
    expect(find.text('Ready to receive'), findsOneWidget);
  });

  testWidgets('name and picture can be changed', (tester) async {
    await show(tester, const Size(390, 780));
    await tester.tap(find.byType(Me));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField), 'Asha');
    await tester.tap(find.text(avatars[1]));
    await tester.tap(find.text('Save'));
    await settle(tester);
    final sent = fake.calls.lastWhere((c) => c.$1 == 'profile').$2;
    expect(sent, {'name': 'Asha', 'avatar': 1});
    // Receiving restarts, so the new name is announced.
    expect(fake.names.last, 'receive');
    expect(model.name, 'Asha');
  });

  test('a renamed device is forgotten by the name it was paired under', () {
    fake.peers.add({'name': 'Old name', 'fingerprint': 'aa'});
    model.refreshPeers();
    model.handle({
      'type': 'found',
      'devices': [
        {'name': 'New name', 'fingerprint': 'aa', 'address': 'x', 'avatar': 3},
      ],
    });
    expect(model.displayName('Old name'), 'New name');
    model.forget(model.devices.single);
    expect(fake.calls.lastWhere((c) => c.$1 == 'forget').$2, {
      'name': 'Old name',
    });
  });

  testWidgets('the banner appears and leaves by itself', (tester) async {
    final notice = ValueNotifier<Notice?>(null);
    await tester.pumpWidget(
      MaterialApp(home: Stack(children: [Toast(notice, dark: false)])),
    );
    notice.value = Notice('Paired with Studio Mac');
    await settle(tester);
    expect(find.text('Paired with Studio Mac'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    expect(find.text('Paired with Studio Mac'), findsNothing);
  });
}
