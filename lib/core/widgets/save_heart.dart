import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../data/listings_repository.dart';

/// The heart on a listing card. Saving is queued, so it works offline.
class SaveHeart extends StatefulWidget {
  const SaveHeart({super.key, required this.listingId, required this.color, this.size = 18});

  final String listingId;

  /// The colour while not saved.
  final Color color;
  final double size;

  @override
  State<SaveHeart> createState() => _SaveHeartState();
}

class _SaveHeartState extends State<SaveHeart> {
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    ListingsRepository.instance.isSaved(widget.listingId).then((saved) {
      if (mounted) setState(() => _saved = saved);
    }, onError: (_) {});
  }

  Future<void> _toggle() async {
    final now = !_saved;
    setState(() => _saved = now);
    if (now) {
      await ListingsRepository.instance.save(widget.listingId);
    } else {
      await ListingsRepository.instance.unsave(widget.listingId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggle,
      child: Padding(
        padding: EdgeInsets.all(4.r),
        child: Icon(
          _saved ? Icons.favorite : Icons.favorite_border,
          color: _saved ? const Color(0xFFEF4444) : widget.color,
          size: widget.size.r,
        ),
      ),
    );
  }
}
