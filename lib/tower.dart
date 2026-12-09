// Draws the tower in real perspective 3D with plain triangles.
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'engine.dart';

/// Colours of a set of levels.
class Skin {
  const Skin(this.top, this.bottom, this.floor, this.danger, this.pole, this.stripe, this.ball, this.hot);

  /// `hot`: the ball, and what it breaks, while a combo is on.
  final Color top, bottom, floor, danger, pole, stripe, ball, hot;
}

const _floors = [0xFFE100, 0x0055FF, 0xFFFFFF, 0x00B7FF, 0x00D62F, 0xA6F000, 0x00D8C0, 0x14257A, 0xFF7A00, 0xFF0A96, 0xFF0022];
const _dangers = [0xFF0022, 0x14257A, 0xFF0A96, 0xFF7A00, 0x0055FF, 0xFFE100, 0x00D62F, 0x00B7FF, 0xFFFFFF];
const _balls = [0xFF0A96, 0x0055FF, 0x00D936, 0xFFE100, 0xFF7A00, 0x00B7FF, 0xFF0022, 0x14257A, 0x00D8C0, 0xFFFFFF];

double _far(Color a, Color b) {
  final r = (a.r + b.r) / 2, dr = a.r - b.r, dg = a.g - b.g, db = a.b - b.b;
  return sqrt((2 + r) * dr * dr + 4 * dg * dg + (3 - r) * db * db) / 3;
}

/// Colours for every level, each a small harmony: a soft sky, a pole in a pale
/// tint of its own, floors in one clear colour, danger and ball in two others.
/// Nothing is carried over from the level before, danger included.
final List<Skin> skins = _makeSkins();

double _lum(Color c) => 0.3 * c.r + 0.59 * c.g + 0.11 * c.b;

List<Skin> _makeSkins() {
  Color c(int v) => Color(0xFF000000 | v);
  Color hsv(double h, double s, double v) => HSVColor.fromAHSV(1, h % 360, s, v).toColor();
  final out = [
    Skin(hsv(199, 0.72, 1), hsv(188, 0.16, 1), c(0xFFE100), c(0x14257A), Colors.white, hsv(199, 0.22, 1), c(0xFFFF0A96), c(0x00D936)),
  ];
  final seen = <String>{};
  final rng = Random(23);
  int pick(List<int> from) => from[rng.nextInt(from.length)];
  for (var n = 1; n < kLevelCount; n++) {
    // Steps round the wheel, leaving the purples out.
    final u = (n * 0.382) % 1.0 * 275, h = (u < 225 ? u : u + 85) % 360;
    final top = hsv(h, 0.66, 1), bottom = hsv(h + (n.isEven ? 22 : -22), 0.2, 1);
    Skin? best, any;
    var bestScore = -1.0, anyScore = -1.0;
    for (var tries = 0; tries < 700; tries++) {
      var ph = [h, h + 180, h + 35, 50.0, 195.0][rng.nextInt(5)] % 360;
      if (ph > 225 && ph < 315) ph = 195;
      final k = Skin(top, bottom, c(pick(_floors)), c(pick(_dangers)), hsv(ph, 0.07, 1), hsv(ph, 0.3, 1), c(pick(_balls)), c(pick(_balls)));
      final last = out.last;
      final score = _score(k, rng);
      if (any == null || score > anyScore) {
        any = k;
        anyScore = score;
      }
      if (k.floor == last.floor || k.danger == last.danger || k.ball == last.ball || k.pole == last.pole) continue;
      if (out.length > 1) {
        final b = out[out.length - 2];
        if (k.floor == b.floor || k.danger == b.danger || k.ball == b.ball) continue;
      }
      if (seen.contains('${k.floor}${k.danger}${k.ball}')) continue;
      if (score > bestScore) {
        bestScore = score;
        best = k;
      }
    }
    // Never left without one, even if no set passes every rule.
    final chosen = best ?? any!;
    seen.add('${chosen.floor}${chosen.danger}${chosen.ball}');
    out.add(chosen);
  }
  return out;
}

/// How well a set reads: its weakest contrast.
double _score(Skin k, Random rng) => [
  _far(k.floor, k.top),
  _far(k.floor, k.bottom),
  _far(k.floor, k.danger) * 0.6,
  0.15 + (_lum(k.floor) - _lum(k.danger)).abs(),
  _far(k.danger, k.top) * 1.1,
  _far(k.floor, k.pole) * 1.1,
  _far(k.floor, k.stripe) * 1.2,
  _far(k.ball, k.floor),
  _far(k.ball, k.danger),
  _far(k.ball, k.pole),
  _far(k.ball, k.stripe) * 1.1,
  _far(k.hot, k.ball),
  _far(k.hot, k.pole),
  _far(k.hot, k.floor),
  _far(k.hot, k.danger),
  0.33 + rng.nextDouble() * 0.06,
      ].reduce(min);

Skin skinFor(int level) => skins[(level - 1) % skins.length];

Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;

/// A floor that has been passed: its slices fly apart.
class Wreck {
  Wreck(this.floor, this.angle, this.kinds, this.smashed);
  final int floor;
  final double angle;
  final List<Kind> kinds;
  final bool smashed;
  double age = 0;
}

class Spark {
  Spark(this.x, this.y, this.z, this.vx, this.vy, this.vz, this.color, this.size);
  double x, y, z, vx, vy, vz, age = 0;
  final Color color;
  final double size;
}

/// What the painter needs; the screen owns and updates it.
class TowerScene {
  TowerScene(this.engine, this.skin);
  final Engine engine;
  Skin skin;
  double camY = 0;
  double shake = 0;
  final List<Wreck> wrecks = [];
  final List<Spark> sparks = [];
  final List<double> trail = []; // past ball heights, newest last
  final _rng = Random(4);

  double _camV = 0, _goal = 0;

  void snapCamera() {
    camY = _goal = Engine.topOf(engine.next);
    _camV = 0;
  }

  void update(double dt) {
    if (dt <= 0) return;
    // The goal follows the falling ball without jumps and never goes back up.
    final goal = min(_goal, max(Engine.topOf(engine.next), engine.y - 1.0));
    // Its speed, but never faster than the ball itself (a floor passing is a step, not a speed).
    final goalV = max((goal - _goal) / dt, min(engine.vy, 0.0));
    _goal = goal;
    // A damped spring that leans into the goal's speed: no sudden starts or stops.
    const w = 12.0;
    for (var left = dt; left > 0; left -= 1 / 240) {
      final h = min(left, 1 / 240);
      _camV += (w * w * (goal - camY) + 2 * w * (0.5 * goalV - _camV)) * h;
      camY += _camV * h;
    }
    if (camY > engine.y + 2.5) camY = engine.y + 2.5; // never lose a fast ball
    shake = max(0, shake - dt * 3);
    trail.add(engine.y);
    if (trail.length > 16) trail.removeAt(0);
    for (final w in wrecks) {
      w.age += dt;
    }
    wrecks.removeWhere((w) => w.age > 0.65);
    for (final s in sparks) {
      s.age += dt;
      s.vy -= 16 * dt;
      s.x += s.vx * dt;
      s.y += s.vy * dt;
      s.z += s.vz * dt;
    }
    sparks.removeWhere((s) => s.age > 0.75);
  }

  void breakFloor(int f, {bool smashed = false}) {
    wrecks.add(Wreck(f, engine.angleOf(f), engine.level.floor(f).s, smashed));
    if (smashed) shake = 1;
    burst(Engine.topOf(f), smashed ? 26 : 9, smashed ? skin.hot : skin.floor);
  }

  void burst(double y, int n, Color color) {
    for (var i = 0; i < n; i++) {
      final a = _rng.nextDouble() * 2 * pi, v = 1.5 + _rng.nextDouble() * 4;
      sparks.add(Spark(0, y + 0.1, kBallAt, cos(a) * v, 2 + _rng.nextDouble() * 4, sin(a) * v, i.isEven ? color : Colors.white, 0.05 + _rng.nextDouble() * 0.08));
    }
  }
}

class _P {
  const _P(this.x, this.y, this.s);
  final double x, y, s; // screen position, pixels per unit there
}

class TowerPainter extends CustomPainter {
  TowerPainter(this.scene, {required Listenable repaint, this.showBall = true, this.center = 0.46, this.poleTop, this.across = 0.5, this.zoom = 1}) : super(repaint: repaint);
  final TowerScene scene;
  final bool showBall;

  /// Where the tower stands from left to right, and how big.
  final double across, zoom;

  /// Height of the pole above the current floor (null: goes on off screen).
  final double? poleTop;

  /// Where the current floor sits on screen (0 top .. 1 bottom).
  final double center;

  static const double _pitch = 0.38;
  static const double _dist = 12.2;
  late double _cx, _cy, _f;
  final double _sp = sin(_pitch), _cp = cos(_pitch);

  // Triangles are collected and drawn in one go, far to near.
  final List<double> _xy = [];
  final List<int> _col = [];

  _P _project(double x, double y, double z) {
    final dy = y - scene.camY;
    final yy = dy * _cp - z * _sp;
    final zz = _dist - (dy * _sp + z * _cp);
    final s = _f / zz;
    return _P(_cx + x * s, _cy - yy * s, s);
  }

  static int _argb(Color c, double light, double alpha) {
    final soft = light < 1 ? pow(light, 0.35).toDouble() : 1.0;
    final warm = c.r > 0.9 && c.b < 0.2, white = c.r > 0.95 && c.b > 0.95;
    double ch(double v, [bool keep = false]) => light <= 1 ? v * (keep ? soft : light) : v + (1 - v) * (light - 1);
    int b(double v) => (v.clamp(0.0, 1.0) * 255).round();
    return (b(c.a * alpha) << 24) | (b(ch(c.r, warm)) << 16) | ((white ? b(c.g * (light < 1 ? sqrt(light) : 1)) : b(ch(c.g))) << 8) | b(ch(c.b, white));
  }

  void _quad(_P a, _P b, _P c, _P d, int ca, int cb, int cc, int cd) {
    _xy.addAll([a.x, a.y, b.x, b.y, c.x, c.y, a.x, a.y, c.x, c.y, d.x, d.y]);
    _col.addAll([ca, cb, cc, ca, cc, cd]);
  }

  void _flush(Canvas canvas) {
    if (_xy.isEmpty) return;
    canvas.drawVertices(
      ui.Vertices.raw(VertexMode.triangles, Float32List.fromList(_xy), colors: Int32List.fromList(_col)),
      BlendMode.dst,
      Paint()..isAntiAlias = true,
    );
    _xy.clear();
    _col.clear();
  }

  // Light from the upper left, towards the viewer.
  static double _shade(double nx, double ny, double nz) => 0.82 + 0.24 * max(0, nx * -0.42 + ny * 0.72 + nz * 0.55);

  /// One slice of a floor between angles a0 and a1 (measured from the front).
  void _slice(double y, double a0, double a1, Color color, bool capStart, bool capEnd, {double dx = 0, double dy = 0, double dz = 0, double alpha = 1, double scale = 1, bool loose = false}) {
    const steps = 3;
    // Profile of the rounded rim: radius, height, normal (out, up).
    const rim = [(kOuter - 0.15, 0.0, 0.0, 1.0), (kOuter - 0.05, -0.04, 0.45, 0.9), (kOuter, -0.15, 1.0, 0.25), (kOuter - 0.02, -kThick + 0.05, 1.0, -0.25), (kOuter - 0.1, -kThick, 0.7, -0.7)];
    final mid = (a0 + a1) / 2, mx = sin(mid) * 1.55, mz = cos(mid) * 1.55;
    _P at(double a, double r, double h) => _project(mx + (sin(a) * r - mx) * scale + dx, y + h * scale + dy, mz + (cos(a) * r - mz) * scale + dz);
    int col(double a, double out, double up) => _argb(color, _shade(sin(a) * out, up, cos(a) * out) + (up > 0.85 && out > 0.3 ? 0.22 : 0), alpha);

    void cap(double a, double side) {
      final side0 = color;
      final n = _argb(side0, 0.66 + 0.2 * max(0, cos(a + side * pi / 2)), alpha);
      final n2 = _argb(side0, 0.6, alpha);
      final top = at(a, kInner, 0), bottom = at(a, kInner, -kThick);
      final edge = at(a, rim.last.$1, rim.last.$2);
      final facing = ((edge.x - top.x) * (bottom.y - top.y) - (edge.y - top.y) * (bottom.x - top.x)) * side;
      if (facing >= 0) return;
      for (var r = 1; r < rim.length; r++) {
        final (r0, h0, _, _) = rim[r - 1];
        final (r1, h1, _, _) = rim[r];
        final p = at(a, r0, h0), q = at(a, r1, h1);
        final cp = Color.lerp(Color(n), Color(n2), -h0 / kThick)!.toARGB32(), cq = Color.lerp(Color(n), Color(n2), -h1 / kThick)!.toARGB32();
        _quad(top, p, q, top, n, cp, cq, n);
      }
      _quad(top, edge, bottom, top, n, n2, n2, n);
    }

    if (capStart) cap(a0, -1);
    if (capEnd) cap(a1, 1);
    for (var k = 0; k < steps; k++) {
      final s0 = a0 + (a1 - a0) * k / steps, s1 = a0 + (a1 - a0) * (k + 1) / steps;
      // Outer rim, only where it faces us.
      for (var r = rim.length - 1; r > 0; r--) {
        final (r0, h0, o0, u0) = rim[r - 1];
        final (r1, h1, o1, u1) = rim[r];
        final a = at(s0, r0, h0), b = at(s1, r0, h0), c = at(s1, r1, h1), d = at(s0, r1, h1);
        final facing = (c.x - a.x) * (d.y - b.y) - (c.y - a.y) * (d.x - b.x);
        if (facing <= 0) continue;
        _quad(a, b, c, d, col(s0, o0, u0), col(s1, o0, u0), col(s1, o1, u1), col(s0, o1, u1));
      }
      if (loose) {
        // Inner wall, seen once a piece has flown off the pole.
        final a = at(s0, kInner, 0), b = at(s1, kInner, 0), c = at(s1, kInner, -kThick), d = at(s0, kInner, -kThick);
        if ((c.x - a.x) * (d.y - b.y) - (c.y - a.y) * (d.x - b.x) < 0) {
          final n = _argb(color, 0.66, alpha), n2 = _argb(color, 0.5, alpha);
          _quad(a, b, c, d, n, n, n2, n2);
        }
      }
      // Top face, with a soft shade next to the pole.
      const edge = kOuter - 0.15;
      final tIn = _argb(color, 0.8, alpha), t0 = col(s0, 0, 1), t1 = col(s1, 0, 1);
      _quad(at(s0, kInner, 0), at(s1, kInner, 0), at(s1, kInner + 0.35, 0), at(s0, kInner + 0.35, 0), tIn, tIn, t1, t0);
      _quad(at(s0, kInner + 0.35, 0), at(s1, kInner + 0.35, 0), at(s1, edge, 0), at(s0, edge, 0), t0, t1, t1, t0);
    }
  }

  void _floor(Canvas canvas, int i) {
    final e = scene.engine;
    if (e.level.isFinish(i)) {
      _ring(i, e);
      _flush(canvas);
      return;
    }
    final f = e.level.floor(i);
    final base = e.angleOf(i);
    const w = 2 * pi / kSlices;
    final order = List.generate(kSlices, (k) => k)..sort((a, b) => cos(base + (a + 0.5) * w).compareTo(cos(base + (b + 0.5) * w)));
    var pole = false;
    for (final k in order) {
      final kind = f.s[k];
      if (kind == Kind.gap) continue;
      final a0 = base + k * w;
      if (!pole && cos(a0 + w / 2) > 0) {
        pole = true;
        _flush(canvas);
        _pole(canvas, Engine.topOf(i), Engine.topOf(i) - kThick);
      }
      final before = f.s[(k + kSlices - 1) % kSlices], after = f.s[(k + 1) % kSlices];
      _slice(Engine.topOf(i), a0, a0 + w, kind == Kind.danger ? scene.skin.danger : scene.skin.floor, before == Kind.gap, after == Kind.gap);
    }
    _flush(canvas);
    _splats(canvas, i, base);
  }

  /// The finish: a chequered ring.
  void _ring(int i, Engine e) {
    const w = 2 * pi / kSlices;
    final base = e.angleOf(i);
    final order = List.generate(kSlices, (k) => k)..sort((a, b) => cos(base + (a + 0.5) * w).compareTo(cos(base + (b + 0.5) * w)));
    for (final k in order) {
      _slice(Engine.topOf(i), base + k * w, base + (k + 1) * w, k.isEven ? const Color(0xFFFFFFFF) : const Color(0xFF1B2140), false, false);
    }
  }

  void _splats(Canvas canvas, int i, double base) {
    for (final s in scene.engine.splats) {
      if (s.floor != i) continue;
      final a = base + s.angle;
      final rng = Random(s.seed);
      final path = Path();
      final y = Engine.topOf(i) + 0.005;
      for (var k = 0; k <= 18; k++) {
        final t = k / 18 * 2 * pi;
        var r = s.size * (0.8 + 0.28 * sin(t * 5 + s.seed) * rng.nextDouble().clamp(0.5, 1.0));
        // Pulled in where it would hang over a gap.
        for (var tries = 0; tries < 4; tries++) {
          final px = sin(a) * kBallAt + cos(t) * r, pz = cos(a) * kBallAt + sin(t) * r;
          if (scene.engine.level.floor(i).at(atan2(px, pz) - base) != Kind.gap && px * px + pz * pz < (kOuter - 0.12) * (kOuter - 0.12)) break;
          r *= 0.55;
        }
        final p = _project(sin(a) * kBallAt + cos(t) * r, y, cos(a) * kBallAt + sin(t) * r);
        k == 0 ? path.moveTo(p.x, p.y) : path.lineTo(p.x, p.y);
      }
      // Only where there is floor under it.
      canvas.drawPath(path..close(), Paint()..color = scene.skin.ball);
    }
  }

  /// The pole between two heights, with stripes winding round it.
  void _pole(Canvas canvas, double yTop, double yBottom) {
    final n = 20, m = max(2, ((yTop - yBottom) * 4).round());
    for (var k = 0; k < n; k++) {
      final a0 = -pi / 2 + pi * k / n, a1 = -pi / 2 + pi * (k + 1) / n;
      for (var j = 0; j < m; j++) {
        final y0 = yTop + (yBottom - yTop) * j / m, y1 = yTop + (yBottom - yTop) * (j + 1) / m;
        int col(double a, double y) {
          final c = _mix(scene.skin.pole, scene.skin.stripe, 0.5 - 0.5 * cos(a * 1.3 + 0.5));
          return _argb(c, _shade(sin(a), 0.15, cos(a)), 1);
        }

        _quad(_project(sin(a0) * kInner, y0, cos(a0) * kInner), _project(sin(a1) * kInner, y0, cos(a1) * kInner), _project(sin(a1) * kInner, y1, cos(a1) * kInner), _project(sin(a0) * kInner, y1, cos(a0) * kInner), col(a0, y0), col(a1, y0), col(a1, y1), col(a0, y1));
      }
    }
    _flush(canvas);
  }

  void _wreck(Canvas canvas, Wreck w, {required bool near}) {
    const step = 2 * pi / kSlices;
    final t = w.age;
    final shrink = (1 - pow(t / 0.65, 1.6)).clamp(0.0, 1.0).toDouble();
    final order = List.generate(kSlices, (k) => k)..sort((a, b) => cos(w.angle + (a + 0.5) * step).compareTo(cos(w.angle + (b + 0.5) * step)));
    for (final k in order) {
      if (w.kinds[k] == Kind.gap || (cos(w.angle + (k + 0.5) * step) > 0) != near) continue;
      final a0 = w.angle + k * step, mid = a0 + step / 2;
      final out = (w.smashed ? 7.0 : 4.6) * t + (k % 3) * 0.7 * t;
      _slice(Engine.topOf(w.floor), a0, a0 + step * 0.94, w.kinds[k] == Kind.danger ? scene.skin.danger : (w.smashed ? scene.skin.hot : scene.skin.floor), true, true,
          dx: sin(mid) * out, dz: cos(mid) * out * 0.7, dy: (w.smashed ? 2.6 : 1.4) * t - 9 * t * t - (k % 4) * 0.5 * t, scale: shrink, loose: true);
    }
    _flush(canvas);
  }

  void _ball(Canvas canvas) {
    final e = scene.engine;
    final hot = e.hot;
    final color = hot ? scene.skin.hot : scene.skin.ball;
    final q = e.squash * e.squash;
    final p = _project(0, e.y - q * 0.1, kBallAt);
    final r = kBallR * p.s;

    // Shadow on the floor below.
    if (!e.level.isFinish(e.next) ? e.kindUnder(e.next) != Kind.gap : true) {
      final h = (e.y - kBallR - Engine.topOf(e.next)).clamp(0.0, 3.0);
      final c = _project(0, Engine.topOf(e.next) + 0.01, kBallAt);
      final sr = r * (1.05 - h * 0.13);
      canvas.drawOval(Rect.fromCenter(center: Offset(c.x, c.y), width: sr * 2, height: sr * 0.95), Paint()..color = Color(_argb(e.level.isFinish(e.next) ? const Color(0xFF888888) : (e.kindUnder(e.next) == Kind.danger ? scene.skin.danger : scene.skin.floor), 0.72, 0.9 - h * 0.2)));
    }

    // Trail of light.
    if (scene.trail.length > 2 && e.vy < -3) {
      var top = p.y;
      for (final h in scene.trail) {
        top = min(top, _project(0, h, kBallAt).y);
      }
      if (p.y - top > r) {
        final w = r * 0.92;
        final path = Path()
          ..moveTo(p.x - r * 0.12, top)
          ..quadraticBezierTo(p.x, top - r * 0.15, p.x + r * 0.12, top)
          ..lineTo(p.x + w, p.y)
          ..lineTo(p.x - w, p.y)
          ..close();
        final light = _mix(color, Colors.white, 0.5);
        canvas.drawPath(
          path,
          Paint()
            ..shader = ui.Gradient.linear(Offset(p.x, top), Offset(p.x, p.y), [light.withValues(alpha: 0), light.withValues(alpha: hot ? 0.95 : 0.8)]),
        );
      }
    }

    final rect = Rect.fromCenter(center: Offset(p.x, p.y), width: r * 2 * (1 + 0.28 * q), height: r * 2 * (1 - 0.26 * q));
    canvas.drawOval(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.4, -0.55),
          radius: 1.15,
          colors: [_mix(color, Colors.white, 0.42), color, _mix(color, Colors.black, 0.2)],
          stops: const [0, 0.5, 1],
        ).createShader(rect),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    _cx = size.width * across;
    _cy = size.height * center;
    _f = min(size.width / 5.9, size.height / 10.2) * _dist * zoom;
    if (scene.shake > 0) {
      canvas.translate(sin(scene.shake * 40) * 7 * scene.shake, cos(scene.shake * 33) * 5 * scene.shake);
    }
    final e = scene.engine;
    final lastDown = e.level.endless ? e.next + 7 : min(e.level.floors, e.next + 7);
    final bottomY = Engine.topOf(lastDown);
    final finishShown = e.level.isFinish(lastDown);
    // Below the last floor drawn the pole just runs on.
    _pole(canvas, bottomY - kThick, bottomY - (finishShown ? 2.0 : 12.0));

    for (var i = lastDown; i >= e.next; i--) {
      _floor(canvas, i);
      final above = i == e.next ? (poleTop != null ? Engine.topOf(i) + poleTop! : scene.camY + 9) : Engine.topOf(i - 1) - kThick;
      if (i == e.next) {
        for (final w in scene.wrecks) {
          _wreck(canvas, w, near: false);
        }
      }
      _pole(canvas, above, Engine.topOf(i));
      if (i == e.next && poleTop != null) {
        final path = Path();
        for (var k = 0; k <= 40; k++) {
          final p = _project(sin(k / 20 * pi) * kInner, above, cos(k / 20 * pi) * kInner);
          k == 0 ? path.moveTo(p.x, p.y) : path.lineTo(p.x, p.y);
        }
        canvas.drawPath(path, Paint()..color = _mix(scene.skin.pole, Colors.white, 0.35));
      }
    }
    for (final w in scene.wrecks) {
      _wreck(canvas, w, near: true);
    }
    for (final s in scene.sparks) {
      final p = _project(s.x, s.y, s.z);
      final k = 1 - s.age / 0.75;
      canvas.drawCircle(Offset(p.x, p.y), s.size * p.s * (0.4 + 0.6 * k), Paint()..color = s.color.withValues(alpha: k));
    }
    if (showBall && !e.dead) _ball(canvas);
  }

  @override
  bool shouldRepaint(TowerPainter old) => true;
}
