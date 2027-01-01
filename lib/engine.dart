// The Rust engine, reached through three C functions that speak JSON.
@DefaultAsset('package:nearwire/engine.dart')
library;

import 'dart:convert';
import 'dart:ffi';

import 'package:ffi/ffi.dart';

@Native<Pointer<Utf8> Function(Pointer<Utf8>)>(symbol: 'nw_command')
external Pointer<Utf8> _command(Pointer<Utf8> command);

@Native<Pointer<Utf8> Function()>(symbol: 'nw_event')
external Pointer<Utf8> _event();

@Native<Void Function(Pointer<Utf8>)>(symbol: 'nw_free')
external void _free(Pointer<Utf8> text);

Map<String, dynamic> _take(Pointer<Utf8> text) {
  final value = jsonDecode(text.toDartString()) as Map<String, dynamic>;
  _free(text);
  return value;
}

class EngineError implements Exception {
  EngineError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Runs one command. Long work reports back through [nextEvent].
Map<String, dynamic> command(
  String cmd, [
  Map<String, dynamic> args = const {},
]) {
  final input = jsonEncode({'cmd': cmd, ...args}).toNativeUtf8();
  try {
    final result = _take(_command(input));
    final error = result['error'];
    if (error != null) throw EngineError(error as String);
    return result;
  } finally {
    malloc.free(input);
  }
}

Map<String, dynamic>? nextEvent() {
  final text = _event();
  return text == nullptr ? null : _take(text);
}
