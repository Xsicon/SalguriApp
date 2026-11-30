import 'package:flutter/material.dart';

/// A soft grey placeholder with a slow shimmer, standing where content
/// (a card, a line of text, a photo) will appear once it has loaded. Pages
/// show these in their real layout instead of a spinner, so nothing jumps
/// when the content arrives.
class SkeletonBox extends StatefulWidget {
  const SkeletonBox({super.key, this.width, this.height = 12, this.radius = 8, this.shape = BoxShape.rectangle});

  final double? width;
  final double height;
  final double radius;
  final BoxShape shape;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? const Color(0xFF22223A) : const Color(0xFFECEFF5);
    final shine = dark ? const Color(0xFF2E2E4A) : const Color(0xFFF7F9FC);
    final still = MediaQuery.of(context).disableAnimations;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = still ? 0.0 : _controller.value;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            shape: widget.shape,
            borderRadius: widget.shape == BoxShape.circle ? null : BorderRadius.circular(widget.radius),
            gradient: LinearGradient(
              begin: Alignment(-1.0 + 3 * t - 1, 0),
              end: Alignment(1.0 + 3 * t - 1, 0),
              colors: [base, shine, base],
              stops: const [0.25, 0.5, 0.75],
            ),
          ),
        );
      },
    );
  }
}
