import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'sound.dart';
import 'tower.dart';

/// Tests switch this off because they cannot download fonts.
bool kUseGoogleFonts = true;

const kInk = Color(0xFF14213D);
const kSoft = Color(0xFF51607C);
const kGo = Color(0xFFFFD400);
const kGold = Color(0xFFFFB300);

TextStyle font({double size = 14, FontWeight weight = FontWeight.w600, Color color = kInk, double? height}) {
  final base = TextStyle(fontSize: size, fontWeight: weight, color: color, height: height);
  return kUseGoogleFonts ? GoogleFonts.outfit(textStyle: base) : base.copyWith(fontFamily: 'Roboto');
}

/// Soft sky of the current skin, with one big pale disc for depth.
class Sky extends StatelessWidget {
  const Sky({super.key, required this.skin, required this.child, this.disc});
  final Skin skin;
  final Widget child;

  /// Where the disc sits (null: none).
  final Alignment? disc;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [skin.top, skin.bottom])),
        child: disc == null ? child : CustomPaint(painter: _Disc(disc!), child: child),
      );
}

class _Disc extends CustomPainter {
  _Disc(this.at);
  final Alignment at;

  @override
  void paint(Canvas canvas, Size size) {
    final c = at.alongSize(size), r = size.width * 0.62;
    canvas.clipRect(Offset.zero & size);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: 0.5), Colors.white.withValues(alpha: 0.02)])
            .createShader(Rect.fromCircle(center: c, radius: r)),
    );
  }

  @override
  bool shouldRepaint(_Disc old) => old.at != at;
}

/// A flat pill that gives a little when pressed.
class PressButton extends StatefulWidget {
  const PressButton({super.key, required this.child, required this.onTap, this.color = kGo, this.height = 60, this.width, this.padding = EdgeInsets.zero});
  final Widget child;
  final VoidCallback onTap;
  final Color color;
  final EdgeInsets padding;
  final double height;
  final double? width;

  @override
  State<PressButton> createState() => _PressButtonState();
}

class _PressButtonState extends State<PressButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: GestureDetector(
          onTapDown: (_) => setState(() => _down = true),
          onTapCancel: () => setState(() => _down = false),
          onTapUp: (_) => setState(() => _down = false),
          onTap: () {
            Sfx.instance.play('tap', volume: 0.6);
            widget.onTap();
          },
          child: AnimatedScale(
            scale: _down ? 0.965 : 1,
            duration: const Duration(milliseconds: 110),
            curve: Curves.easeOut,
            child: Container(
              width: widget.width,
              height: widget.height,
              padding: widget.padding,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(widget.height / 2)),
              child: widget.child,
            ),
          ),
        ),
      );
}

class RoundButton extends StatelessWidget {
  const RoundButton({super.key, required this.icon, required this.tip, required this.onTap});
  final IconData icon;
  final String tip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tip,
        child: Material(
          color: Colors.white.withValues(alpha: 0.42),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () {
              Sfx.instance.play('tap', volume: 0.6);
              onTap();
            },
            child: SizedBox(width: 46, height: 46, child: Icon(icon, color: kInk, size: 22)),
          ),
        ),
      );
}

class SoundButton extends StatelessWidget {
  const SoundButton({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: Sfx.instance.enabled,
        builder: (_, on, _) => RoundButton(icon: on ? Icons.volume_up_rounded : Icons.volume_off_rounded, tip: on ? 'Sound on' : 'Sound off', onTap: Sfx.instance.toggle),
      );
}

Route<T> fadeRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 320),
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
    );

class StarRow extends StatelessWidget {
  const StarRow({super.key, required this.count, this.size = 14, this.on = kGold, this.off = const Color(0xFFD9E0EA)});
  final int count;
  final double size;
  final Color on, off;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [for (var i = 0; i < 3; i++) Icon(Icons.star_rounded, size: size, color: i < count ? on : off)],
      );
}
