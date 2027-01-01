// Reads a NearWire QR code with the camera. Decoding is done on the device by
// a Dart port of ZXing; no frame or result is sent anywhere.

import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:zxing2/qrcode.dart';

import 'theme.dart';

/// The QR text in one camera frame, or null.
String? decodeFrame(
  Uint8List bytes,
  int width,
  int height,
  int rowBytes, {
  required bool bgra,
}) {
  // The middle square is where the user holds the code.
  final side = width < height ? width : height;
  final left = (width - side) ~/ 2, top = (height - side) ~/ 2;
  final step = side > 720 ? 2 : 1;
  final out = side ~/ step;
  final pixels = Int32List(out * out);
  final pixel = bgra ? 4 : 1;
  for (var y = 0; y < out; y++) {
    final row = (top + y * step) * rowBytes;
    for (var x = 0; x < out; x++) {
      final at = row + (left + x * step) * pixel;
      // Green is a good stand-in for brightness in a BGRA frame.
      final v = bytes[bgra ? at + 1 : at];
      pixels[y * out + x] = 0xff000000 | v << 16 | v << 8 | v;
    }
  }
  try {
    final source = RGBLuminanceSource(out, out, pixels);
    return QRCodeReader().decode(BinaryBitmap(HybridBinarizer(source))).text;
  } on ReaderException {
    return null;
  }
}

/// Pops with the text of the first NearWire code seen.
class Scanner extends StatefulWidget {
  const Scanner({super.key});

  @override
  State<Scanner> createState() => _ScannerState();
}

class _ScannerState extends State<Scanner> {
  CameraController? _camera;
  String? _error;
  bool _busy = false;
  DateTime _last = DateTime(0);

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    try {
      final cameras = await availableCameras();
      final camera = CameraController(
        cameras.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.back,
          orElse: () => cameras.first,
        ),
        ResolutionPreset.high,
        enableAudio: false,
      );
      await camera.initialize();
      if (!mounted) return camera.dispose();
      setState(() => _camera = camera);
      await camera.startImageStream(_frame);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No camera. Allow it, or paste the code.');
      }
    }
  }

  void _frame(CameraImage image) {
    final now = DateTime.now();
    if (_busy || now.difference(_last).inMilliseconds < 250) return;
    _busy = true;
    _last = now;
    final plane = image.planes.first;
    final text = decodeFrame(
      plane.bytes,
      image.width,
      image.height,
      plane.bytesPerRow,
      bgra: image.format.group == ImageFormatGroup.bgra8888,
    );
    if (text != null && text.startsWith('nearwire://') && mounted) {
      Navigator.pop(context, text);
      return;
    }
    _busy = false;
  }

  @override
  void dispose() {
    _camera?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      title: Text('Scan their code', style: type(18, Colors.white, 600)),
    ),
    body: Center(
      child: _camera == null
          ? Text(_error ?? 'Starting camera…', style: type(16, Colors.white))
          : ClipRRect(
              borderRadius: BorderRadius.circular(32),
              child: CameraPreview(_camera!),
            ),
    ),
  );
}
