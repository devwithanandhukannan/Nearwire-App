// The coloured icon for a file: a page in its type's colour with a small
// drawing and the extension.

import 'package:flutter/widgets.dart';

import 'icons.dart';
import 'model.dart' show extension;
import 'theme.dart';

const _kinds = <String, (int, String)>{
  'HEIC': (0xFF3F7BF6, 'img'),
  'HEIF': (0xFF3F7BF6, 'img'),
  'JPG': (0xFF2F8DF0, 'img'),
  'JPEG': (0xFF2F8DF0, 'img'),
  'GIF': (0xFF1FA3C4, 'img'),
  'PNG': (0xFF1FA3C4, 'img'),
  'WEBP': (0xFF1FA3C4, 'img'),
  'PDF': (0xFFD92D26, 'txt'),
  'DOC': (0xFF2A62D8, 'txt'),
  'DOCX': (0xFF2A62D8, 'txt'),
  'TXT': (0xFF767A84, 'txt'),
  'XLS': (0xFF279A61, 'tab'),
  'XLSX': (0xFF279A61, 'tab'),
  'CSV': (0xFF279A61, 'tab'),
  'PPT': (0xFFE0592A, 'pie'),
  'PPTX': (0xFFE0592A, 'pie'),
  'KEY': (0xFF1B83E8, 'pie'),
  'MP4': (0xFFD63C85, 'play'),
  'MOV': (0xFFD63C85, 'play'),
  'MKV': (0xFFD63C85, 'play'),
  'WEBM': (0xFFD63C85, 'play'),
  'AVI': (0xFFD63C85, 'play'),
  'MP3': (0xFF8A4FE0, 'note'),
  'WAV': (0xFF8A4FE0, 'note'),
  'M4A': (0xFF8A4FE0, 'note'),
  'FLAC': (0xFF8A4FE0, 'note'),
  'OGG': (0xFF8A4FE0, 'note'),
  'SQL': (0xFF3079C4, 'db'),
  'HTML': (0xFFDD5424, 'code'),
  'HTM': (0xFFDD5424, 'code'),
  'ZIP': (0xFF7C4DF0, 'box'),
  'RAR': (0xFF7C4DF0, 'box'),
  '7Z': (0xFF7C4DF0, 'box'),
  'APK': (0xFF3A9A58, 'box'),
};

String _label(String name) {
  final e = extension(name).toUpperCase();
  return e.isEmpty || e.length > 5 ? 'FILE' : e;
}

Color fileColor(String name) =>
    Color((_kinds[_label(name)] ?? (0xFF767A84, 'txt')).$1);

Path _rects(List<(double, double, double, double, double)> all) {
  final path = Path();
  for (final (x, y, w, h, r) in all) {
    path.addRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
    );
  }
  return path;
}

final _page = svgPath(
  'M22 0h46l32 31v61a22 22 0 0 1-22 22H22A22 22 0 0 1 0 92V22A22 22 0 0 1 22 0z',
);
final _fold = svgPath('M68 0l32 31H80A12 12 0 0 1 68 19z');

Path _drawing(String kind) => switch (kind) {
  'img' => svgPath(
    'M14 44l11-17 8 11 4-5 9 11z',
  )..addOval(Rect.fromCircle(center: const Offset(20, 22), radius: 4)),
  'txt' => _rects([(14, 21, 22, 6, 3), (14, 34, 38, 6, 3)]),
  'tab' => _rects([
    (14, 18, 12, 12, 2),
    (29, 18, 12, 12, 2),
    (14, 33, 12, 12, 2),
    (29, 33, 12, 12, 2),
  ]),
  'pie' => svgPath(
    'M28 18v14h14a14 14 0 1 1-14-14zM32 15a13 13 0 0 1 13 13H32z',
  ),
  'play' => svgPath(
    'M17 18.5c0-2 2-3 3.8-2L41 28.5c1.7 1 1.7 3.3 0 4.3L20.8 45c-1.8 1-3.8 0-3.8-2z',
  ),
  'note' => svgPath(
    'M24 18l20-4v24a6.5 5.5 0 1 1-4-5V22l-12 2.4V42a6.5 5.5 0 1 1-4-5z',
  ),
  'db' => svgPath(
    'M15 23c4 5 24 5 28 0v6c-4 5-24 5-28 0zM15 33c4 5 24 5 28 0v6c-4 6-24 6-28 0z',
  )..addOval(const Rect.fromLTWH(15, 14, 28, 10)),
  'box' =>
    svgPath(
        'M15 27h28v15a4 4 0 0 1-4 4H19a4 4 0 0 1-4-4zM29 30l-7 7h4v5h6v-5h4z',
      )
      ..fillType = PathFillType.evenOdd
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(13, 16, 32, 8),
          const Radius.circular(2),
        ),
      ),
  _ => Path(),
};

class FileIcon extends StatelessWidget {
  const FileIcon(
    this.name, {
    super.key,
    this.width = 52,
    this.folder = false,
    this.glow = true,
  });

  final String name;
  final double width;
  final bool folder, glow;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size(width, width * 1.14),
      painter: _FilePainter(
        folder ? 'DIR' : _label(name),
        folder ? blue : fileColor(name),
        folder ? 'box' : (_kinds[_label(name)]?.$2 ?? 'txt'),
        glow,
      ),
    ),
  );
}

class _FilePainter extends CustomPainter {
  _FilePainter(this.label, this.color, this.drawing, this.glow);
  final String label, drawing;
  final Color color;
  final bool glow;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    if (glow) {
      final under = Rect.fromCenter(
        center: const Offset(50, 112),
        width: 84,
        height: 38,
      );
      canvas.drawOval(
        under,
        Paint()
          ..shader = RadialGradient(
            colors: [color.withValues(alpha: .34), color.withValues(alpha: 0)],
          ).createShader(under),
      );
    }
    canvas.drawPath(_page, Paint()..color = color);
    canvas.drawPath(_fold, Paint()..color = const Color(0x57FFFFFF));
    canvas.drawPath(
      _drawing(drawing),
      Paint()..color = const Color(0xFFFFFFFF),
    );
    final text = TextPainter(
      text: TextSpan(
        text: label,
        style: type(
          label.length > 4 ? 23 : 27,
          const Color(0xFFFFFFFF),
          700,
          0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text.paint(
      canvas,
      Offset(
        50 - text.width / 2,
        94 - text.computeDistanceToActualBaseline(TextBaseline.alphabetic),
      ),
    );
    text.dispose();
  }

  @override
  bool shouldRepaint(_FilePainter old) =>
      old.label != label || old.color != color || old.glow != glow;
}
