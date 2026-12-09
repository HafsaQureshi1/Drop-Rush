import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:whirl_drop/engine.dart';
import 'package:whirl_drop/main.dart';
import 'package:whirl_drop/progress.dart';
import 'package:whirl_drop/sound.dart';
import 'package:whirl_drop/tower.dart';

/// Plays by turning the tower, no faster than a thumb can: to the nearest gap
/// when it can be reached in time, otherwise to somewhere safe.
bool botWins(LevelSpec spec, {int? stopAt}) {
  final e = Engine(spec);
  const turnSpeed = 7.0; // radians a second
  for (var t = 0.0; t < 240 && !e.over && (stopAt == null || e.next < stopAt); t += 1 / 60) {
    double nearest(Kind want) {
      for (var d = 0.0; d <= pi; d += 0.05) {
        for (final s in [d, -d]) {
          final here = -(e.angleOf(e.next) + s);
          final f = spec.floor(e.next);
          if (f.at(here) == want && f.at(here - 0.1) == want && f.at(here + 0.1) == want) return s;
        }
      }
      return 0;
    }

    final toGap = nearest(Kind.gap), toSafe = nearest(Kind.safe);
    final h = e.y - kBallR - Engine.topOf(e.next);
    final left = (e.vy + sqrt(e.vy * e.vy + 2 * kGravity * max(0, h))) / kGravity;
    final aim = (spec.isFinish(e.next) || toGap.abs() / turnSpeed < left * 0.9) ? toGap : (toSafe.abs() < toGap.abs() ? toSafe : toGap);
    e.turn += aim.clamp(-turnSpeed / 60, turnSpeed / 60);
    e.step(1 / 60, (_, _) {});
  }
  return stopAt == null ? e.won : e.next >= stopAt;
}

void main() {
  setUp(() {
    kUseGoogleFonts = false;
    Sfx.disabled = true;
    SharedPreferences.setMockInitialValues({});
  });

  test('60 levels: every floor has a gap and room to land, and they get longer', () {
    for (var n = 1; n <= kLevelCount; n++) {
      final l = LevelSpec.level(n);
      for (var i = 0; i < l.floors; i++) {
        final s = l.floor(i).s;
        var run = 0, best = 0;
        for (var k = 0; k < kSlices * 2; k++) {
          run = s[k % kSlices] == Kind.gap ? run + 1 : 0;
          best = max(best, run);
        }
        expect(best, greaterThanOrEqualTo(3), reason: 'level $n floor $i gap');
        expect(s.where((k) => k == Kind.safe).length, greaterThanOrEqualTo(6), reason: 'level $n floor $i');
        if (i < 2) expect(s.contains(Kind.danger), isFalse);
      }
    }
    expect(LevelSpec.level(1).floors, 12);
    expect(LevelSpec.level(60).floors, 48);
    int reds(int n) => [for (var i = 0; i < 12; i++) LevelSpec.level(n).floor(i).s.where((k) => k == Kind.danger).length].fold(0, (a, b) => a + b);
    expect(reds(60), greaterThan(reds(1) * 2));
    expect({for (var n = 1; n <= kLevelCount; n++) LevelSpec.level(n).signature}.length, kLevelCount);
  });

  test('every level has its own colours', () {
    expect(skins.length, kLevelCount);
    expect({for (final k in skins) '${k.top}${k.floor}${k.danger}${k.ball}'}.length, kLevelCount);
    for (var i = 1; i < skins.length; i++) {
      final a = skins[i - 1], b = skins[i];
      expect(a.top == b.top || a.floor == b.floor || a.ball == b.ball || a.pole == b.pole || a.danger == b.danger, isFalse, reason: 'level ${i + 1}');
    }
  });

  test('every level can be won at thumb speed', () {
    final lost = [for (var n = 1; n <= kLevelCount; n++) if (!botWins(LevelSpec.level(n))) n];
    expect(lost, isEmpty);
  });

  test('endless goes on past 100 floors', () {
    expect(botWins(LevelSpec.endless(77), stopAt: 100), isTrue);
  });

  test('red kills, a combo smashes red', () {
    final l = LevelSpec.level(40);
    final f = [for (var i = 2; i < l.floors; i++) i].firstWhere((i) => l.floor(i).s.contains(Kind.danger));
    Engine over(int combo) {
      final e = Engine(l, floor: f)..combo = combo;
      for (var k = 0; k < 400 && e.kindUnder(f) != Kind.danger; k++) {
        e.turn += 0.02;
      }
      e.turn += 0.03;
      e.y = Engine.topOf(f) + kBallR + 0.02;
      e.vy = -8;
      return e;
    }

    final a = over(0)..step(1 / 60, (_, _) {});
    expect(a.dead, isTrue);
    final b = over(kSmash)..step(1 / 60, (_, _) {});
    expect(b.dead, isFalse);
    expect(b.next, f + 1);
  });

  testWidgets('splash, menu, play', (t) async {
    await t.pumpWidget(const WhirlDropApp());
    for (var i = 0; i < 90; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(find.byTooltip('All levels'), findsOneWidget);
    await t.tap(find.text('Play'));
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 60));
    }
    expect(find.text('Level 1'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a saved game carries on; one from a changed level does not', (t) async {
    final l = LevelSpec.level(3);
    SavedRun save(String sig) => SavedRun(level: 3, seed: l.seed, signature: sig, floor: 6, score: 21, bounces: 4);
    SharedPreferences.setMockInitialValues({'flutter.run': jsonEncode(save('old').toJson())});
    expect(await Progress.run(), isNull);
    await t.pumpWidget(MaterialApp(home: GameScreen(level: 3, resume: save(l.signature))));
    await t.pump(const Duration(milliseconds: 30));
    expect(find.text('21'), findsOneWidget);
    expect(find.text('Level 3'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('results are kept', (t) async {
    await Progress.complete(1, 2, 50);
    await Progress.complete(1, 1, 80);
    expect(await Progress.unlocked(), 2);
    expect((await Progress.stars())[1], 2);
    expect((await Progress.best())[1], 80);
    expect(await Progress.endless(90), 90);
    expect(await Progress.endless(40), 90);
  });

  testWidgets('fits a small phone', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    for (final w in [const MenuScreen(), const LevelsScreen(), const GameScreen(level: 60)]) {
      await t.pumpWidget(MaterialApp(home: w));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 60));
      }
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    }
  });
}
