import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'engine.dart';
import 'progress.dart';
import 'sound.dart';
import 'theme.dart';
import 'tower.dart';

/// Radians the tower turns for a full-width swipe.
const double kTurnPerWidth = 4.2;

class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.level, this.resume});

  /// 0 = endless.
  final int level;
  final SavedRun? resume;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late Engine _e;
  late TowerScene _scene;
  late final Ticker _ticker;
  final _frame = ValueNotifier<int>(0);
  final _hud = ValueNotifier<int>(0);
  Duration _last = Duration.zero;
  bool _started = false, _paused = false;
  bool _showEnd = false;
  int _best = 0;
  String? _shout;
  int _shoutId = 0;
  Timer? _endTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_tick);
    _build(widget.resume);
    _ticker.start();
  }

  void _build(SavedRun? r) {
    final spec = r != null ? r.spec : (widget.level == 0 ? LevelSpec.endless(Random().nextInt(1 << 20)) : LevelSpec.level(widget.level));
    _e = Engine(spec, floor: r?.floor ?? 0, score: r?.score ?? 0, bounces: r?.bounces ?? 0);
    _scene = TowerScene(_e, _skin())..snapCamera();
    _started = false;
    _paused = false;
    _showEnd = false;
    _shout = null;
  }

  Skin _skin() => _e.level.endless ? skins[(_e.next ~/ 24) % skins.length] : skinFor(_e.level.number);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _save();
    _endTimer?.cancel();
    _ticker.dispose();
    _frame.dispose();
    _hud.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    _save();
    if (_started && !_e.over && mounted) setState(() => _paused = true);
  }

  void _save() {
    if (!_e.over && (_e.next > 0 || _e.score > 0)) Progress.saveRun(SavedRun.of(_e));
  }

  @visibleForTesting
  Engine get debugEngine => _e;

  void _tick(Duration t) {
    final dt = ((t - _last).inMicroseconds / 1e6).clamp(0.0, 1 / 24);
    _last = t;
    if (!_paused) {
      if (!_e.over) _e.step(dt, _on);
      _scene.update(dt);
    }
    _frame.value++;
  }

  void _on(Ev ev, int floor) {
    final sfx = Sfx.instance;
    switch (ev) {
      case Ev.bounce:
        sfx.play('bounce', volume: 0.55);
        sfx.haptic();
      case Ev.pass:
        _scene.breakFloor(floor);
        sfx.play('pass${min(_e.combo, 5)}', volume: 0.7);
        if (_e.combo >= 2) _say(_e.combo >= kSmash ? 'x${_e.combo}  Smash ready!' : 'x${_e.combo}');
        if (_e.level.endless) _scene.skin = _skin();
        if (floor % 5 == 4) _save();
      case Ev.smash:
        _scene.breakFloor(floor, smashed: true);
        sfx.play('smash');
        sfx.haptic(HapticKind.heavy);
        _say('Smash!');
      case Ev.die:
        _scene.burst(_e.y, 34, _scene.skin.ball);
        _scene.shake = 1;
        sfx.play('die');
        sfx.haptic(HapticKind.heavy);
        _finish(false);
      case Ev.win:
        for (var i = 0; i < 4; i++) {
          _scene.burst(_e.y + i * 0.3, 22, i.isEven ? kGo : _scene.skin.ball);
        }
        sfx.play('win');
        sfx.haptic(HapticKind.medium);
        _finish(true);
    }
    _hud.value++;
  }

  void _say(String s) {
    _shout = s;
    _shoutId++;
  }

  Future<void> _finish(bool won) async {
    await Progress.clearRun();
    if (_e.level.endless) {
      _best = await Progress.endless(_e.score);
    } else if (won) {
      _best = await Progress.complete(_e.level.number, _e.stars, _e.score);
    } else {
      _best = (await Progress.best())[_e.level.number] ?? 0;
    }
    if (!mounted) return;
    _endTimer = Timer(Duration(milliseconds: won ? 1100 : 750), () {
      if (mounted) setState(() => _showEnd = true);
    });
  }

  void _restart() {
    _endTimer?.cancel();
    Progress.clearRun();
    setState(() => _build(null));
  }

  void _nextLevel() {
    if (widget.level >= kLevelCount) {
      Navigator.of(context).maybePop();
      return;
    }
    Navigator.of(context).pushReplacement(fadeRoute(GameScreen(level: widget.level + 1)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ValueListenableBuilder<int>(
        valueListenable: _hud,
        builder: (context, _, child) => Sky(skin: _scene.skin, disc: const Alignment(0, -0.1), child: child!),
        child: LayoutBuilder(
          builder: (context, c) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: (_) {},
            child: Listener(
              onPointerMove: (p) {
                if (_e.over || _paused) return;
                _e.turn += p.delta.dx / min(c.maxWidth, 480) * kTurnPerWidth;
                if (!_started) setState(() => _started = true);
              },
              child: Stack(
                children: [
                  Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: TowerPainter(_scene, repaint: _frame)))),
                  Positioned(top: 0, left: 0, right: 0, child: SafeArea(child: _top())),
                  if (!_started && !_e.over) Positioned(left: 0, right: 0, bottom: 70, child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: _hint()))),
                  if (_paused) Positioned.fill(child: _pauseCard()),
                  if (_showEnd) Positioned.fill(child: _endCard()),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _hint() => IgnorePointer(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.swipe_rounded, size: 24, color: kInk),
                  const SizedBox(width: 10),
                  Text('Swipe to turn the tower', style: font(size: 16)),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(color: _scene.skin.danger, shape: BoxShape.circle, border: Border.all(color: kInk, width: 2)),
                  ),
                  const SizedBox(width: 10),
                  Text('Do not land on this', style: font(size: 16)),
                ],
              ),
            ],
          ),
        ),
      );

  Widget _top() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: ValueListenableBuilder<int>(
        valueListenable: _hud,
        builder: (context, _, _) => Column(
          children: [
            Row(
              children: [
                RoundButton(icon: Icons.arrow_back_rounded, tip: 'Back', onTap: () => Navigator.of(context).maybePop()),
                Expanded(
                  child: Column(
                    children: [
                      Text(_e.level.endless ? 'Endless' : 'Level ${_e.level.number}', style: font(size: 18)),
                      if (!_e.level.endless) ...[
                        const SizedBox(height: 6),
                        Container(
                          width: 120,
                          height: 6,
                          alignment: Alignment.centerLeft,
                          decoration: BoxDecoration(color: kInk.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(3)),
                          child: AnimatedFractionallySizedBox(
                            duration: const Duration(milliseconds: 200),
                            widthFactor: _e.progress,
                            child: Container(decoration: BoxDecoration(color: kInk, borderRadius: BorderRadius.circular(3))),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SoundButton(),
              ],
            ),
            const SizedBox(height: 8),
            Text('${_e.score}', style: font(size: 56, weight: FontWeight.w700, height: 1)),
            if (_shout != null)
              TweenAnimationBuilder<double>(
                key: ValueKey(_shoutId),
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 850),
                builder: (_, t, _) => Opacity(
                  opacity: t < 0.6 ? 1 : (1 - (t - 0.6) / 0.4).clamp(0.0, 1.0),
                  child: Transform.scale(
                    scale: 0.7 + 0.3 * Curves.elasticOut.transform(min(1, t * 1.6)),
                    child: Text(_shout!, style: font(size: 20, weight: FontWeight.w700, color: kInk)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _shade(Widget child) => ColoredBox(
        color: kInk.withValues(alpha: 0.5),
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.85, end: 1),
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutBack,
            builder: (_, s, c) => Transform.scale(scale: s, child: c),
            child: Container(
              width: 300,
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(40)),
              child: child,
            ),
          ),
        ),
      );

  Widget _wide(String label, VoidCallback onTap, {bool quiet = false}) => PressButton(
        onTap: onTap,
        width: double.infinity,
        color: quiet ? const Color(0xFFEEF2F8) : kGo,
        height: 58,
        child: Text(label, style: font(size: 17)),
      );

  Widget _pauseCard() => _shade(Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Paused', style: font(size: 24, weight: FontWeight.w700)),
          const SizedBox(height: 20),
          _wide('Continue', () => setState(() => _paused = false)),
          const SizedBox(height: 10),
          _wide('Restart', _restart, quiet: true),
        ],
      ));

  Widget _endCard() {
    final won = _e.won;
    final pct = (_e.progress * 100).floor();
    return _shade(Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (won) ...[StarRow(count: _e.stars, size: 48), const SizedBox(height: 8)],
        Text(won ? 'Level ${_e.level.number} Complete' : (_e.level.endless ? 'Game Over' : '$pct% down'), style: font(size: 23, weight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text('Score ${_e.score}', style: font(size: 17)),
        Text('Best ${max(_best, won || _e.level.endless ? _e.score : 0)}', style: font(size: 15, color: kSoft, weight: FontWeight.w500)),
        const SizedBox(height: 20),
        if (won) ...[
          _wide(widget.level >= kLevelCount ? 'Menu' : 'Next level', _nextLevel),
          const SizedBox(height: 10),
          _wide('Play again', _restart, quiet: true),
        ] else ...[
          _wide('Try again', _restart),
          const SizedBox(height: 10),
          _wide('Menu', () => Navigator.of(context).maybePop(), quiet: true),
        ],
      ],
    ));
  }
}
