import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Draws the app icon. Does nothing unless MAKE_ICON is set.
///   MAKE_ICON=1 flutter test test/icon_test.dart
/// Then: dart run flutter_launcher_icons
const _navyTop = Color(0xFF0D1B5E), _navyBottom = Color(0xFF050A2B);
const _yellow = Color(0xFFFFD400), _pink = Color(0xFFFF0A96);

/// The O of the logo: a floor seen from above with its gap, and the ball.
void _paint(Canvas canvas, double s, {required bool background}) {
  final c = Offset(s / 2, s / 2);
  if (background) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, s, s),
      Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, s), [_navyTop, _navyBottom]),
    );
    // Floors further down the tower, fading into the dark.
    for (var i = 0; i < 3; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: s * (0.44 - i * 0.075)),
        -pi / 4 + 0.5 + (i + 1) * 1.25,
        2 * pi - 1.0,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.045
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: 0.07 - i * 0.018),
      );
    }
  }
  final r = s * 0.25, w = s * 0.16;
  final ring = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round;
  const start = -pi / 4 + 0.52, sweep = 2 * pi - 1.04;
  // Soft shadow under the ring and ball.
  final shadow = Paint()
    ..color = Colors.black.withValues(alpha: 0.45)
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.025);
  canvas.drawArc(Rect.fromCircle(center: c + Offset(0, s * 0.03), radius: r), start, sweep, false, Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..color = shadow.color
    ..maskFilter = shadow.maskFilter);
  canvas.drawArc(
    Rect.fromCircle(center: c, radius: r),
    start,
    sweep,
    false,
    ring..shader = ui.Gradient.linear(c - Offset(0, r + w), c + Offset(0, r + w), [const Color(0xFFFFE45C), _yellow, const Color(0xFFFFB300)], [0, 0.45, 1]),
  );
  final br = s * 0.1;
  canvas.drawCircle(c + Offset(0, s * 0.02), br, shadow);
  canvas.drawCircle(
    c,
    br,
    Paint()..shader = ui.Gradient.radial(c - Offset(br * 0.4, br * 0.5), br * 1.5, [const Color(0xFFFF7CC6), _pink, const Color(0xFFC4006E)], [0, 0.5, 1]),
  );
}

Future<void> _save(String path, double s, {required bool background}) async {
  final rec = ui.PictureRecorder();
  _paint(Canvas(rec), s, background: background);
  final img = await rec.endRecording().toImage(s.toInt(), s.toInt());
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  test('app icon', () async {
    if (Platform.environment['MAKE_ICON'] == null) return;
    await _save('assets/icon/icon.png', 1024, background: true);
    // Adaptive icon: the launcher crops to the middle; keep the mark inside it.
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    canvas.translate(1024 * 0.17, 1024 * 0.17);
    _paint(canvas, 1024 * 0.66, background: false);
    final img = await rec.endRecording().toImage(1024, 1024);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    File('assets/icon/foreground.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}
