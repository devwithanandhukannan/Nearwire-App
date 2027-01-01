// Drives the app's engine against the `nearwire` command-line tool. Set
// NEARWIRE_CLI to its path; without it the test is skipped.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nearwire/engine.dart' as engine;

Future<Map<String, dynamic>> waitFor(String type, List<String> seen) async {
  final end = DateTime.now().add(const Duration(seconds: 60));
  while (DateTime.now().isBefore(end)) {
    final e = engine.nextEvent();
    if (e == null) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      continue;
    }
    seen.add(e['type'] as String);
    if (e['type'] == 'failed') throw StateError(e['message'] as String);
    if (e['type'] == type) return e;
  }
  throw StateError('no "$type" event; saw $seen');
}

void main() {
  final cli = Platform.environment['NEARWIRE_CLI'];

  test(
    'files go both ways between the app engine and the command line',
    () async {
      final work = await Directory.systemTemp.createTemp('nearwire');
      addTearDown(() => work.delete(recursive: true));
      String path(String name) => '${work.path}${Platform.pathSeparator}$name';
      final data = List<int>.generate(
        9 << 20,
        (i) => (i * 31 + i ~/ 977) & 255,
      );
      await File(path('photo.bin')).writeAsBytes(data);

      engine.command('start', {'home': path('app'), 'name': 'app'});
      final seen = <String>[];

      // Command line -> app.
      engine.command('receive', {'dir': path('app-in')});
      final ticket = engine.command('ticket')['ticket'] as String;
      final sender = await Process.start(cli!, [
        '--home', path('cli'), '--name', 'cli', //
        'send', path('photo.bin'), '--ticket', ticket,
      ]);
      sender.stdout.drain<void>();
      sender.stderr.drain<void>();
      final question = await waitFor('approve', seen);
      expect(question['count'], 1);
      expect(Directory(path('app-in')).listSync().whereType<File>(), isEmpty);
      engine.command('answer', {'id': question['id'], 'yes': true});
      expect(await sender.exitCode, 0);
      await waitFor('saved', seen);
      expect(await File(path('app-in/photo.bin')).readAsBytes(), data);

      // App -> command line.
      final receiver = await Process.start(cli, [
        '--home', path('cli2'), '--name', 'cli2', //
        'receive', '--dir', path('cli-in'), '--port', '0', '--yes', '--once',
        '--no-discovery', '--qr', '--host', '127.0.0.1',
      ]);
      receiver.stderr.drain<void>();
      final theirs = await receiver.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .first;
      final job = engine.command('send', {
        'ticket': theirs,
        'files': [path('photo.bin')],
      })['job'];
      expect(
        engine.command('space', {'dir': work.path})['total'],
        greaterThan(0),
      );
      final sent = await waitFor('sent', seen);
      expect(sent['state'], 'completed');
      expect(sent['job'], job);
      expect(await receiver.exitCode, 0);
      expect(await File(path('cli-in/photo.bin')).readAsBytes(), data);
      engine.command('stop');
    },
    skip: cli == null ? 'NEARWIRE_CLI is not set' : false,
  );
}
