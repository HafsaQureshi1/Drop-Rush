import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'engine.dart';
import 'game.dart';
import 'progress.dart';
import 'splash.dart';
import 'theme.dart';
import 'tower.dart';


/// A tower that turns by itself, with the ball bouncing: splash and menu.
class ShowTower extends StatefulWidget {
  const ShowTower({super.key, required this.skin, this.level = 4, this.center = 0.5, this.across = 0.5, this.zoom = 1});
  final double across, zoom;
  final Skin skin;
  final int level;
  final double center;

  @override
  State<ShowTower> createState() => _ShowTowerState();
}

class _ShowTowerState extends State<ShowTower> with SingleTickerProviderStateMixin {
  late TowerScene _scene;
  late final Ticker _ticker;
  final _frame = ValueNotifier<int>(0);
  Duration _last = Duration.zero;
  double _v = 0;

  @override
  void initState() {
    super.initState();
    _scene = _make();
    _ticker = createTicker((t) {
      final dt = ((t - _last).inMicroseconds / 1e6).clamp(0.0, 1 / 24);
      _last = t;
      final e = _scene.engine;
      // Never lands on danger or falls through: it just bounces on show.
      _v -= kGravity * dt;
      e.y += _v * dt;
      e.vy = _v;
      e.squash = max(0, e.squash - dt * 6);
      if (_v < 0 && e.y - kBallR <= 0) {
        e.y = kBallR;
        _v = kBounce;
        e.squash = 1;
      }
      e.turn += dt * 0.45;
      _scene.trail.add(e.y);
      if (_scene.trail.length > 12) _scene.trail.removeAt(0);
      _frame.value++;
    })
      ..start();
  }

  TowerScene _make() => TowerScene(Engine(LevelSpec.level(widget.level)), widget.skin)..snapCamera();

  @override
  void didUpdateWidget(ShowTower old) {
    super.didUpdateWidget(old);
    if (old.level != widget.level) _scene = _make();
    _scene.skin = widget.skin;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.infinite, painter: TowerPainter(_scene, repaint: _frame, center: widget.center, across: widget.across, zoom: widget.zoom));
}

class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key});

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  int _unlocked = 1, _stars = 0, _endless = 0;
  SavedRun? _run;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final u = await Progress.unlocked(), s = await Progress.stars(), e = await Progress.bestEndless(), r = await Progress.run();
    if (!mounted) return;
    setState(() {
      _unlocked = u;
      _stars = s.values.fold(0, (a, b) => a + b);
      _endless = e;
      _run = r;
    });
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(fadeRoute(page));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final levelRun = _run != null && _run!.level > 0 ? _run : null;
    final endlessRun = _run != null && _run!.level == 0 ? _run : null;
    final shown = levelRun?.level ?? _unlocked;
    final skin = skinFor(shown);
    final size = MediaQuery.sizeOf(context);
    final small = size.height < 720;
    return Scaffold(
      body: Sky(
        skin: skin,
        disc: const Alignment(0.55, -0.12),
        child: Stack(
          children: [
            Positioned.fill(child: ShowTower(skin: skin, level: shown, center: small ? 0.42 : 0.45, across: 0.74, zoom: 1.12)),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        RoundButton(icon: Icons.question_mark_rounded, tip: 'How to play', onTap: () => showHowToPlay(context)),
                        const Spacer(),
                        const SoundButton(),
                      ],
                    ),
                    SizedBox(height: small ? 14 : 34),
                    Wordmark(size: small ? 28 : 36, ball: skin.floor),
                    const Spacer(),
                    Text('Level', style: font(size: 17, weight: FontWeight.w500)),
                    Text('$shown', style: font(size: small ? 64 : 96, weight: FontWeight.w700, height: 1.05)),
                    SizedBox(height: small ? 10 : 18),
                    PressButton(
                      width: double.infinity,
                      height: 72,
                      color: kInk,
                      padding: const EdgeInsets.fromLTRB(28, 8, 8, 8),
                      onTap: () => _open(GameScreen(level: shown, resume: levelRun)),
                      child: Row(
                        children: [
                          Text(levelRun != null ? 'Continue' : 'Play', style: font(size: 21, color: Colors.white)),
                          const Spacer(),
                          Container(
                            width: 56,
                            height: 56,
                            decoration: const BoxDecoration(color: kGo, shape: BoxShape.circle),
                            child: const Icon(Icons.arrow_forward_rounded, color: kInk, size: 26),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Tooltip(
                            message: 'All levels',
                            child: _chip(Icons.star_rounded, 'Levels', '$_stars', () => _open(const LevelsScreen())),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: _chip(Icons.all_inclusive_rounded, 'Endless', _endless > 0 ? '$_endless' : null, () => _open(GameScreen(level: 0, resume: endlessRun)))),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(IconData icon, String label, String? value, VoidCallback onTap) => PressButton(
        width: double.infinity,
        height: 56,
        color: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        onTap: onTap,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: kInk, size: 20),
              const SizedBox(width: 8),
              Text(label, style: font(size: 16)),
              if (value != null) ...[const SizedBox(width: 8), Text(value, style: font(size: 16, color: kSoft, weight: FontWeight.w500))],
            ],
          ),
        ),
      );
}

void showHowToPlay(BuildContext context) {
  Widget step(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: const Color(0xFFF1F5FA), borderRadius: BorderRadius.circular(21)),
              child: Icon(icon, size: 22, color: kInk),
            ),
            const SizedBox(width: 14),
            Expanded(child: Text(text, style: font(size: 15, weight: FontWeight.w500, height: 1.3))),
          ],
        ),
      );
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(36)),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('How to Play', style: font(size: 24, weight: FontWeight.w700)),
              const SizedBox(height: 18),
              step(Icons.swipe_rounded, 'Swipe left or right to turn the tower.'),
              step(Icons.south_rounded, 'Line up a gap under the ball and it drops through.'),
              step(Icons.dangerous_rounded, 'Each level has one danger colour. Landing on it ends the game.'),
              step(Icons.local_fire_department_rounded, 'Drop through 3 floors in one fall and the ball smashes whatever it lands on, danger too.'),
              step(Icons.flag_rounded, 'Reach the chequered floor to win. Fewer bounces, more stars.'),
              const SizedBox(height: 8),
              PressButton(width: double.infinity, height: 60, onTap: () => Navigator.pop(context), child: Text('Got it', style: font(size: 17))),
            ],
          ),
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------

const _paper = Skin(Color(0xFFFFFFFF), Color(0xFFF4F7FB), kGo, kInk, Colors.white, Colors.white, kInk, kInk);

class LevelsScreen extends StatefulWidget {
  const LevelsScreen({super.key});

  @override
  State<LevelsScreen> createState() => _LevelsScreenState();
}

class _LevelsScreenState extends State<LevelsScreen> {
  int _unlocked = 1;
  Map<int, int> _stars = {};
  SavedRun? _run;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final u = await Progress.unlocked(), s = await Progress.stars(), r = await Progress.run();
    if (!mounted) return;
    setState(() {
      _unlocked = u;
      _stars = s;
      _run = r;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Sky(
          skin: _paper,
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
                      child: Row(
                        children: [
                          RoundButton(icon: Icons.arrow_back_rounded, tip: 'Back', onTap: () => Navigator.of(context).maybePop()),
                          Expanded(child: Center(child: Text('Levels', style: font(size: 22)))),
                          const SizedBox(width: 46),
                        ],
                      ),
                    ),
                    Expanded(
                      child: GridView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, mainAxisSpacing: 14, crossAxisSpacing: 14),
                        itemCount: kLevelCount,
                        itemBuilder: (_, i) => _tile(i + 1),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  Widget _tile(int n) {
    final open = n <= _unlocked, now = n == _unlocked;
    return Semantics(
      label: open ? 'Level $n' : 'Level $n, locked',
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          color: open ? null : const Color(0xFFE9EEF5),
          gradient: open ? LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [skinFor(n).top, skinFor(n).bottom]) : null,
          border: now ? Border.all(color: kInk, width: 3) : null,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: !open
              ? null
              : () async {
                  await Navigator.of(context).push(fadeRoute(GameScreen(level: n, resume: _run?.level == n ? _run : null)));
                  _load();
                },
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: open
                ? [Text('$n', style: font(size: 21, weight: FontWeight.w700)), const SizedBox(height: 3), StarRow(count: _stars[n] ?? 0, size: 15, on: kInk, off: const Color(0x3314213D))]
                : [Icon(Icons.lock_rounded, size: 20, color: const Color(0xFF8C99AD))],
          ),
        ),
      ),
    ),
    );
  }
}
