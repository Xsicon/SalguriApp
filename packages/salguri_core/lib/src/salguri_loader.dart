import 'package:flutter/material.dart';

import 'salguri.dart';
import 'strings.dart';

/// The branded loader, the same as salguri.com's: the Salguri mark and name,
/// a thin bar sliding across, and "Loading Salguri" under it. For a whole
/// page (the app starting, a screen deciding where to go), never for a
/// button or a small part of a page.
class SalguriLoader extends StatelessWidget {
  const SalguriLoader({super.key, this.label});

  /// Under the bar; "Loading Salguri" in the app's language by default.
  final String? label;

  static const _navy = Color(0xFF0D2440);

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final language = Salguri.isStarted ? Salguri.instance.language.value : 'en';
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          radius: 0.9,
          colors: dark ? const [Color(0xFF15152B), Color(0xFF0A0A14)] : const [Colors.white, Color(0xFFF4F8FF)],
        ),
      ),
      child: Center(
        child: Semantics(
          liveRegion: true,
          label: label ?? CoreStrings.of(language).loadingSalguri,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset('assets/salguri-mark.png', package: 'salguri_core', width: 38, height: 42, fit: BoxFit.contain),
                  const SizedBox(width: 10),
                  Text(
                    'SALGURI',
                    style: TextStyle(
                      color: dark ? Colors.white : _navy,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _SlidingBar(track: dark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFDFE7F3)),
              const SizedBox(height: 18),
              Text(
                label ?? CoreStrings.of(language).loadingSalguri,
                style: TextStyle(
                  color: dark ? Colors.white.withValues(alpha: 0.6) : const Color(0xFF718096),
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A 136×3 track with a short blue gradient sliding across every 1.25 s
/// (still and full when the system asks for less motion).
class _SlidingBar extends StatefulWidget {
  const _SlidingBar({required this.track});

  final Color track;

  @override
  State<_SlidingBar> createState() => _SlidingBarState();
}

class _SlidingBarState extends State<_SlidingBar> with SingleTickerProviderStateMixin {
  static const _width = 136.0;
  static const _slider = _width * 0.42;

  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1250))..repeat();
  late final _position = CurvedAnimation(parent: _controller, curve: Curves.easeInOut);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const gradient = LinearGradient(colors: [Color(0xFF0000FF), Color(0xFF6C8CFF)]);
    final still = MediaQuery.of(context).disableAnimations;
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: Container(
        width: _width,
        height: 3,
        color: widget.track,
        child: still
            ? const DecoratedBox(decoration: BoxDecoration(gradient: gradient))
            : AnimatedBuilder(
                animation: _position,
                builder: (context, child) => Transform.translate(
                  // From just off the left edge to past the right one, like the website's.
                  offset: Offset(_slider * (-1.1 + 4.5 * _position.value), 0),
                  child: child,
                ),
                child: const Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: _slider,
                    height: 3,
                    child: DecoratedBox(decoration: BoxDecoration(gradient: gradient)),
                  ),
                ),
              ),
      ),
    );
  }
}
