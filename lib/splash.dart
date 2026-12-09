// The logo, drawn from circles and stems (no font), and the splash around it.
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'menu.dart';
import 'theme.dart';

const kTagline = 'Turn. Drop. Smash.';

/// Letters share one circle (radius .38) and one stroke (.24). y runs from 0 at
/// the top of a small letter to 1 at its foot.
const _c = 0.5, _rad = 0.38, _stroke = 0.24, _gap = 0.14;
const _circle = Rect.fromLTWH(_c - _rad, _c - _rad, _rad * 2, _rad * 2);

class _Letter {
  _Letter(this.w, void Function(Path p) draw) {
    draw(path);
  }
  final double w;
  final Path path = Path();
}

final _d = _Letter(1, (p) => p
  ..moveTo(0.88, -0.42)
  ..lineTo(0.88, 0.5)
  ..arcTo(_circle, 0, 2 * pi - 0.001, false)
  ..lineTo(0.88, 0.88));
final _r = _Letter(0.86, (p) => p
  ..moveTo(0.12, 0.88)
  ..lineTo(0.12, 0.5)
  ..arcTo(_circle, pi, pi * 0.72, false));
// A floor of the tower seen from above, with its gap.
final _o = _Letter(1, (p) => p.addArc(_circle, -pi / 4 + 0.52, 2 * pi - 1.04));
final _p = _Letter(1, (p) => p
  ..moveTo(0.12, 1.3)
  ..lineTo(0.12, 0.5)
  ..arcTo(_circle, pi, 2 * pi - 0.001, false)
  ..lineTo(0.12, 0.12));
final _u = _Letter(1, (p) => p
  ..moveTo(0.12, 0.12)
  ..lineTo(0.12, 0.5)
  ..arcTo(_circle, pi, -pi, false)
  ..lineTo(0.88, 0.12));
final _s = _Letter(0.84, (p) => p
  ..addArc(const Rect.fromLTRB(0.14, 0.12, 0.7, 0.5), -0.5, -(pi * 1.5 - 0.5))
  ..arcTo(const Rect.fromLTRB(0.14, 0.5, 0.7, 0.88), -pi / 2, pi * 1.5 - 0.5, false));
final _h = _Letter(1, (p) => p
  ..moveTo(0.12, -0.42)
  ..lineTo(0.12, 0.88)
  ..moveTo(0.12, 0.5)
  ..arcTo(_circle, pi, pi, false)
  ..lineTo(0.88, 0.88));

const _pitch = 1.46;

/// Letters with their places. The p of "drop" runs straight down into the h of
/// "rush": one long stem holds the two words together.
final List<(_Letter, Offset)> _mark = () {
  final out = <(_Letter, Offset)>[];
  var x = 0.0;
  for (final l in [_d, _r, _o, _p]) {
    out.add((l, Offset(x, 0)));
    x += l.w + _gap;
  }
  final stem = out.last.$2.dx;
  x = stem;
  for (final l in [_s, _u, _r]) {
    x -= l.w + _gap;
    out.add((l, Offset(x, _pitch)));
  }
  out.add((_h, Offset(stem, _pitch)));
  return out;
}();
final _left = _mark.map((m) => m.$2.dx).reduce(min);
final _right = _mark.map((m) => m.$2.dx + m.$1.w).reduce(max);
const _top = -0.54, _bottom = _pitch + 1.0;
final _ring = _mark[2].$2 + const Offset(_c, _c);

/// The logo. [t] 0..1 draws the strokes in.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 40, this.color = kInk, this.ring, required this.ball, this.t = 1, this.o = true});
  final double size, t;
  final Color color, ball;
  final Color? ring;

  /// Whether to draw the O here (the splash brings its own).
  final bool o;

  static Size sizeFor(double s) => Size((_right - _left) * s, (_bottom - _top) * s);

  /// Middle of the O, from the top left corner of the logo.
  static Offset ringAt(double s) => (_ring - Offset(_left, _top)) * s;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Drop Rush',
        child: CustomPaint(size: sizeFor(size), painter: _MarkPainter(size, color, ring ?? color, ball, t, o)),
      );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.unit, this.color, this.ring, this.ball, this.t, this.o);
  final double unit, t;
  final Color color, ring, ball;
  final bool o;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(unit);
    canvas.translate(-_left, -_top);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    for (var i = 0; i < _mark.length; i++) {
      final (l, at) = _mark[i];
      if (identical(l, _o)) {
        if (o) _paintRing(canvas, at + const Offset(_c, _c), 1, ring, ball, 0);
        continue;
      }
      // Strokes run in from the O outwards.
      final order = [1, 0, 0, 0, 1, 2, 2, 1][i];
      final k = Curves.easeInOutCubic.transform(((t - order * 0.18) / 0.6).clamp(0.0, 1.0));
      if (k <= 0) continue;
      for (final m in l.path.shift(at).computeMetrics()) {
        canvas.drawPath(m.extractPath(0, m.length * k), pen);
      }
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.t != t || old.unit != unit || old.color != color || old.ring != ring || old.ball != ball || old.o != o;
}

/// The O: ring, gap and ball.
void _paintRing(Canvas canvas, Offset c, double unit, Color ring, Color ball, double turn) {
  canvas.save();
  canvas.translate(c.dx, c.dy);
  canvas.scale(unit);
  canvas.drawArc(
    Rect.fromCircle(center: Offset.zero, radius: _rad),
    -pi / 4 + 0.52 + turn,
    2 * pi - 1.04,
    false,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round
      ..color = ring,
  );
  canvas.drawCircle(Offset.zero, 0.155, Paint()..color = ball);
  canvas.restore();
}

// ---------------------------------------------------------------------------

/// Looking straight down the tower: paper-cut layers rush past the ball, the
/// last ring settles into the O and the other letters draw themselves from it.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  static const _end = 3.5;
  final _time = ValueNotifier<double>(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  bool _gone = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((now) {
      _time.value += ((now - _last).inMicroseconds / 1e6).clamp(0.0, 1 / 20);
      _last = now;
      if (_time.value >= _end && !_gone) {
        _gone = true;
        Navigator.of(context).pushReplacement(fadeRoute(const MenuScreen()));
      }
    })
      ..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: kSplash,
        body: LayoutBuilder(builder: (context, box) {
          final size = box.biggest;
          final unit = min(size.width * 0.64, 360.0) / Wordmark.sizeFor(1).width;
          final mark = Wordmark.sizeFor(unit);
          final at = Offset((size.width - mark.width) / 2, size.height * 0.45 - mark.height / 2);
          return ValueListenableBuilder<double>(
            valueListenable: _time,
            builder: (context, t, _) {
              final letters = ((t - 1.75) / 0.95).clamp(0.0, 1.0);
              final text = Curves.easeOut.transform(((t - 2.35) / 0.45).clamp(0.0, 1.0));
              return Stack(
                children: [
                  Positioned.fill(child: CustomPaint(painter: _Tunnel(t, at + Wordmark.ringAt(unit), unit))),
                  Positioned(left: at.dx, top: at.dy, child: Wordmark(size: unit, color: Colors.white, ball: _ballColor, t: letters, o: false)),
                  Positioned(
                    left: 24,
                    right: 24,
                    top: at.dy + mark.height + 34 + 12 * (1 - text),
                    child: Opacity(opacity: text, child: Text(kTagline, textAlign: TextAlign.center, style: font(size: 17, weight: FontWeight.w500, color: Colors.white))),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: size.height * 0.09,
                    child: Center(
                      child: Opacity(
                        opacity: ((t - 1.8) / 0.3).clamp(0.0, 1.0),
                        child: Container(
                          width: 120,
                          height: 4,
                          alignment: Alignment.centerLeft,
                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.28), borderRadius: BorderRadius.circular(2)),
                          child: FractionallySizedBox(
                            widthFactor: Curves.easeInOut.transform(((t - 1.8) / (_end - 2.0)).clamp(0.0, 1.0)),
                            child: Container(decoration: BoxDecoration(color: kGo, borderRadius: BorderRadius.circular(2))),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        }),
      );
}

const kSplash = Color(0xFF0A4DFF);
const _ballColor = Color(0xFFFF0A96);

class _Tunnel extends CustomPainter {
  _Tunnel(this.t, this.o, this.unit);
  final double t, unit;

  /// Where the O of the logo is.
  final Offset o;

  // From the nearest layer to the deepest.
  static const _layers = [Color(0xFFFFD400), Color(0xFFFF0A96), Color(0xFF00CFFF), Color(0xFFFFFFFF), Color(0xFF00D68F), Color(0xFFFFD400), kSplash];

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.center(Offset.zero);
    final far = size.bottomRight(Offset.zero).distance / 2 + 40;
    // How far the ball has fallen, in layers.
    final fall = Curves.easeInOutSine.transform((t / 1.55).clamp(0.0, 1.0)) * (_layers.length + 1.6) - 1.0;
    final all = Offset.zero & size;
    canvas.drawRect(all, Paint()..color = kSplash);
    for (var i = _layers.length - 2; i >= 0; i--) {
      // Hole of this layer: opens as the ball comes near, then rushes past.
      final depth = i + 1 - fall;
      final hole = far * 0.36 * pow(1.95, -depth * 1.35) * (depth > 4.6 ? max(0.0, 5.6 - depth) : 1);
      if (hole >= far) continue;
      final turn = t * (i.isEven ? 1.3 : -1.1) + i * 1.7;
      final path = Path()..fillType = PathFillType.evenOdd;
      path.addRect(all.inflate(40));
      path.addPath(_hole(mid, hole.toDouble(), turn), Offset.zero);
      // Soft shadow on the layer below.
      canvas.drawPath(
        path.shift(const Offset(0, 6)),
        Paint()
          ..color = const Color(0x38001A4D)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, (hole * 0.07 + 4).clamp(4, 22).toDouble()),
      );
      canvas.drawPath(path, Paint()..color = _layers[i]);
    }

    // Quiet floors turning behind the logo.
    final calm = Curves.easeOut.transform(((t - 1.6) / 0.9).clamp(0.0, 1.0));
    if (calm > 0) {
      for (var i = 0; i < 4; i++) {
        final r = size.width * (0.3 + i * 0.27) * (0.86 + 0.14 * calm);
        canvas.drawArc(
          Rect.fromCircle(center: o, radius: r),
          t * (i.isEven ? 0.35 : -0.28) + i * 1.9,
          2 * pi - 1.15,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = size.width * 0.15
            ..color = Colors.white.withValues(alpha: calm * (0.085 - i * 0.015)),
        );
      }
    }

    // The ball, then the ring that closes round it and slides into the logo.
    final settle = Curves.easeInOutCubic.transform(((t - 1.5) / 0.6).clamp(0.0, 1.0));
    final grow = Curves.easeOutBack.transform(((t - 1.25) / 0.45).clamp(0.0, 1.0));
    final c = Offset.lerp(mid, o, settle)!;
    final scale = ui.lerpDouble(150, unit, settle)!;
    if (grow > 0) _paintRing(canvas, c, scale * grow, kGo, _ballColor, -(1 - settle) * 4.2);
    final ballR = ui.lerpDouble(26 + sin(t * 9) * 2, scale * 0.155, grow)!;
    canvas.drawCircle(
      c + const Offset(0, 5),
      ballR,
      Paint()
        ..color = Color.fromRGBO(0, 20, 70, 0.25 * (1 - settle))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawCircle(c, ballR, Paint()..color = Color.lerp(Colors.white, _ballColor, grow.clamp(0.0, 1.0))!);
  }

  /// A round hole with one soft notch: the gap in a floor.
  Path _hole(Offset c, double r, double turn) {
    final p = Path();
    const n = 160;
    for (var k = 0; k <= n; k++) {
      final a = k / n * 2 * pi;
      final d = (a - pi) / 0.55;
      final q = c + Offset.fromDirection(a + turn, r * (1 + 0.22 * exp(-d * d)));
      k == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
    }
    return p..close();
  }

  @override
  bool shouldRepaint(_Tunnel old) => old.t != t;
}
