import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:whirl_drop/engine.dart';
import 'package:whirl_drop/main.dart';
import 'package:whirl_drop/sound.dart';
import 'package:whirl_drop/tower.dart';

/// Renders screenshots to PNG. Does nothing unless SNAPSHOT_DIR is set.
///   SNAPSHOT_DIR=screenshots FONT_DIR=FLUTTER_SDK/bin/cache/artifacts/material_fonts flutter test test/snapshot_test.dart
Future<void> _loadFonts(String dir) async {
  Future<ByteData> read(String n) async => ByteData.sublistView(File('$dir/$n').readAsBytesSync());
  final roboto = FontLoader('Roboto');
  for (final f in ['roboto-regular.ttf', 'roboto-medium.ttf', 'roboto-bold.ttf', 'roboto-black.ttf']) {
    roboto.addFont(read(f));
  }
  await roboto.load();
  await (FontLoader('MaterialIcons')..addFont(read('materialicons-regular.otf'))).load();
}

void main() {
  final dir = Platform.environment['SNAPSHOT_DIR'], fontDir = Platform.environment['FONT_DIR'];

  Future<void> shoot(WidgetTester tester, Widget app, String name, {int frames = 30, Future<void> Function()? then}) async {
    if (fontDir != null) await tester.runAsync(() => _loadFonts(fontDir));
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: key, child: app));
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 33));
    }
    if (then != null) await then();
    await tester.runAsync(() async {
      final image = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('$dir/$name.png')..parent.createSync(recursive: true);
      file.writeAsBytesSync(bytes!.buffer.asUint8List());
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  }

  setUp(() {
    kUseGoogleFonts = false;
    Sfx.disabled = true;
    SharedPreferences.setMockInitialValues({'flutter.unlocked': 5, 'flutter.stars': ['1:3', '2:2', '3:3', '4:1']});
  });

  testWidgets('snapshot: splash', (t) async {
    if (dir == null) return;
    await shoot(t, const WhirlDropApp(), 'splash', frames: 100);
    await shoot(t, const WhirlDropApp(), 'dev/splash_start', frames: 18);
    await shoot(t, const WhirlDropApp(), 'dev/splash_burst', frames: 32);
    await shoot(t, const WhirlDropApp(), 'dev/splash_letters', frames: 64);
  });
  testWidgets('snapshot: menu', (t) async {
    if (dir == null) return;
    await shoot(t, const MaterialApp(debugShowCheckedModeBanner: false, home: MenuScreen()), 'menu', frames: 24);
  });
  testWidgets('snapshot: levels', (t) async {
    if (dir == null) return;
    await shoot(t, const MaterialApp(debugShowCheckedModeBanner: false, home: LevelsScreen()), 'levels');
  });

  for (final page in [0, 1, 2]) {
    testWidgets('snapshot: colours $page', (t) async {
      if (dir == null) return;
      await shoot(
        t,
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: GridView.count(
            crossAxisCount: 5,
            childAspectRatio: 78 / 200,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (var n = page * 20 + 1; n <= page * 20 + 20; n++) Sky(skin: skinFor(n), child: ClipRect(child: CustomPaint(painter: TowerPainter(TowerScene(Engine(LevelSpec.level(n), floor: 3), skinFor(n))..snapCamera(), repaint: ValueNotifier(0))))),
            ],
          ),
        ),
        'dev/colours_$page',
        frames: 2,
      );
    });
  }

  for (final n in [1, 4, 8, 11, 14, 17, 20]) {
    testWidgets('snapshot: level $n', (t) async {
      if (dir == null) return;
      await shoot(t, MaterialApp(debugShowCheckedModeBanner: false, home: GameScreen(level: n)), 'level_$n', frames: 9, then: () async {
        if (n == 1 || n == 14) return;
        // Let it fall through a few floors, then catch it mid-air.
        final e = (t.state(find.byType(GameScreen)) as dynamic).debugEngine as Engine;
        for (var i = 0; i < 400 && e.combo < 4; i++) {
          for (var k = 0; k < kSlices && e.kindUnder(e.next) != Kind.gap; k++) {
            e.turn += 0.13;
          }
          e.turn += 0.13;
          await t.pump(const Duration(milliseconds: 16));
        }
      });
    });
  }
}
