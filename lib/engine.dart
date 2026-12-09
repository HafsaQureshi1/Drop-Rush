// Drop Rush rules: floors, levels and the ball. Pure Dart, no Flutter.
import 'dart:math';

const int kSlices = 24;
const int kLevelCount = 60;

/// Distances in world units.
const double kGap = 3.0; // between floors
const double kBallR = 0.34;
const double kBallAt = 1.62; // ball's distance from the middle
const double kInner = 0.72, kOuter = 2.35, kThick = 0.42;

const double kGravity = 27;
const double kBounce = 10.2;
const double kMaxFall = 21;

/// Floors passed in one fall before the ball smashes what it lands on.
const int kSmash = 3;

enum Kind { gap, safe, danger }

class FloorSpec {
  FloorSpec(this.s, this.start, this.spin);
  final List<Kind> s;

  /// Starting turn and turning speed (radians, radians a second).
  final double start, spin;

  Kind at(double local) {
    final a = local % (2 * pi);
    return s[(a / (2 * pi) * kSlices).floor() % kSlices];
  }
}

class LevelSpec {
  LevelSpec.level(this.number) : _seed = number * 7919, endless = false;
  LevelSpec.endless(this._seed) : number = 0, endless = true;

  final int number;
  final bool endless;
  final int _seed;
  final Map<int, FloorSpec> _cache = {};

  int get seed => _seed;
  double get _t => (number - 1) / (kLevelCount - 1);

  /// Floors before the finish (endless: none).
  late final int floors = endless ? 1 << 30 : (12 + 36 * pow(_t, 0.9)).round();

  bool isFinish(int i) => !endless && i == floors;

  FloorSpec floor(int i) => _cache[i] ??= _make(i);

  FloorSpec _make(int i) {
    if (isFinish(i)) return FloorSpec(List.filled(kSlices, Kind.safe), 0, 0);
    final rng = Random(_seed * 31 + i * 101);
    final t = endless ? min(1.0, i / 120) : _t;
    final ramp = endless ? t : min(1.0, t + (i / floors) * 0.12);
    final s = List.filled(kSlices, Kind.safe);

    // The gap walks round the tower, so the way down is a spiral.
    final gap = (5.2 - 2.0 * ramp).round().clamp(3, 5);
    final turn = 3 + (_seed % 3);
    final g0 = (i * turn + rng.nextInt(5)) % kSlices;
    for (var k = 0; k < gap; k++) {
      s[(g0 + k) % kSlices] = Kind.gap;
    }
    // Sometimes a second, narrower way down.
    if (rng.nextDouble() < 0.4 - 0.25 * ramp) {
      final g1 = (g0 + gap + 5 + rng.nextInt(6)) % kSlices;
      for (var k = 0; k < 3; k++) {
        s[(g1 + k) % kSlices] = Kind.gap;
      }
    }
    // Danger: none on the first two floors.
    if (i > 1) {
      final most = (endless ? 2 + 8 * t : (number == 1 ? 2 : 2 + 8 * ramp)).round();
      var left = rng.nextInt(most + 1) + (ramp > 0.3 ? 1 : 0);
      while (left > 0) {
        final run = min(left, 1 + rng.nextInt(3));
        final at = rng.nextInt(kSlices);
        for (var k = 0; k < run; k++) {
          final j = (at + k) % kSlices;
          if (s[j] == Kind.safe) s[j] = Kind.danger;
        }
        left -= run;
      }
      // Never more than three red slices side by side.
      var run = 0;
      for (var j = 0; j < kSlices * 2; j++) {
        run = s[j % kSlices] == Kind.danger ? run + 1 : 0;
        if (run > 3) {
          s[j % kSlices] = Kind.safe;
          run = 0;
        }
      }
      // Always leave room to land.
      if (s.where((k) => k == Kind.safe).length < 6) {
        for (var j = 0; j < kSlices; j += 2) {
          if (s[j] == Kind.danger) s[j] = Kind.safe;
        }
      }
    }
    var spin = 0.0;
    if (i > 2 && rng.nextDouble() < (endless ? 0.4 * t : (number < 12 ? 0 : 0.1 + 0.35 * t))) {
      spin = (0.35 + 0.75 * ramp) * (rng.nextBool() ? 1 : -1);
    }
    return FloorSpec(s, 0, spin);
  }

  /// Fingerprint, so an old save never lands on a changed level.
  String get signature {
    var h = 0x811c9dc5;
    for (var i = 0; i < min(floors, 60); i++) {
      for (final k in floor(i).s) {
        h = ((h ^ (k.index + 1 + i)) * 0x01000193) & 0xffffffff;
      }
    }
    return h.toRadixString(16);
  }
}

enum Ev { bounce, pass, smash, die, win }

class Splat {
  Splat(this.floor, this.angle, this.size, this.seed);
  final int floor, seed;
  final double angle, size;
}

class Engine {
  Engine(this.level, {int floor = 0, this.score = 0, this.bounces = 0, this.turn = 0}) : next = floor {
    y = topOf(next) + kBallR + 1.7;
    if (floor > 0) {
      // Come back over something safe.
      for (var k = 0; k < kSlices && kindUnder(next) != Kind.safe; k++) {
        turn += 2 * pi / kSlices;
      }
    } else {
      while (kindUnder(0) != Kind.safe) {
        turn += 2 * pi / kSlices;
      }
    }
  }

  final LevelSpec level;

  /// Next floor below the ball.
  int next;
  int score, bounces;
  int combo = 0, bestCombo = 0;

  /// How far the player has turned the tower.
  double turn;
  double y = 0, vy = 0, time = 0;
  bool dead = false, won = false;

  /// Squash of the ball after a bounce: 1 = flat, easing to 0.
  double squash = 0;
  final List<Splat> splats = [];

  bool get over => dead || won;
  bool get hot => combo >= kSmash;

  static double topOf(int i) => -i * kGap;

  double angleOf(int i) {
    final f = level.floor(i);
    return turn + f.start + f.spin * time;
  }

  Kind kindUnder(int i) => level.floor(i).at(-angleOf(i));

  /// Progress 0..1 down the tower.
  double get progress => level.endless ? 0 : (next / level.floors).clamp(0.0, 1.0);

  int get stars {
    final par = level.floors;
    return bounces <= par * 1.0 ? 3 : (bounces <= par * 1.9 ? 2 : 1);
  }

  void step(double dt, void Function(Ev e, int floor) on) {
    while (dt > 0 && !over) {
      final h = min(dt, 1 / 120);
      dt -= h;
      time += h;
      squash = max(0, squash - h * 6);
      vy = max(-kMaxFall, vy - kGravity * h);
      y += vy * h;
      while (!over && vy < 0 && y - kBallR <= topOf(next)) {
        final f = next;
        final kind = kindUnder(f);
        if (kind == Kind.gap) {
          next++;
          combo++;
          bestCombo = max(bestCombo, combo);
          score += combo * (level.endless ? 1 : 1 + level.number ~/ 10);
          on(Ev.pass, f);
          continue;
        }
        y = topOf(f) + kBallR;
        if (level.isFinish(f)) {
          won = true;
          score += 20;
          on(Ev.win, f);
        } else if (hot) {
          next++;
          score += combo * 2;
          combo = 0;
          vy = kBounce;
          squash = 1;
          on(Ev.smash, f);
        } else if (kind == Kind.danger) {
          dead = true;
          on(Ev.die, f);
        } else {
          combo = 0;
          bounces++;
          vy = kBounce;
          squash = 1;
          splats.add(Splat(f, -angleOf(f), 0.34 + (bounces * 37 % 10) * 0.014, bounces));
          if (splats.length > 60) splats.removeAt(0);
          on(Ev.bounce, f);
        }
      }
    }
  }
}
