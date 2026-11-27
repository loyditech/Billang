import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

enum BilliePose { wave, calendar }

/// Renders specific poses from `assets/images/billie_character_sheet.png`.
class BillieArtwork extends StatefulWidget {
  const BillieArtwork({
    this.pose = BilliePose.wave,
    this.transparentBackground = false,
    super.key,
  });

  final BilliePose pose;
  final bool transparentBackground;

  @override
  State<BillieArtwork> createState() => _BillieArtworkState();
}

class _BillieArtworkState extends State<BillieArtwork> {
  static ui.Image? _cachedSheet;
  static Future<ui.Image>? _loadingFuture;

  ui.Image? _image;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_cachedSheet != null) {
      setState(() => _image = _cachedSheet);
      return;
    }

    _loadingFuture ??= _decodeAsset();
    final decoded = await _loadingFuture!;
    _cachedSheet = decoded;

    if (!mounted) return;
    setState(() => _image = decoded);
  }

  static Future<ui.Image> _decodeAsset() async {
    final bytes = await rootBundle.load('assets/images/billie_character_sheet.png');
    final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _BilliePainter(
        image: _image,
        pose: widget.pose,
        transparentBackground: widget.transparentBackground,
      ),
      child: const SizedBox.expand(),
    );
  }
}

class _BilliePainter extends CustomPainter {
  _BilliePainter({
    required this.image,
    required this.pose,
    required this.transparentBackground,
  });

  final ui.Image? image;
  final BilliePose pose;
  final bool transparentBackground;

  @override
  void paint(Canvas canvas, Size size) {
    if (image == null) return;
    final src = image!;

    final crop = switch (pose) {
      BilliePose.wave => Rect.fromLTWH(0, 0, src.width * 0.5, src.height * 0.48),
      BilliePose.calendar => Rect.fromLTWH(
          src.width * 0.5,
          0,
          src.width * 0.5,
          src.height * 0.48,
        ),
    };

    if (!transparentBackground) {
      canvas.drawColor(Colors.white, BlendMode.srcOver);
    }

    final fitted = applyBoxFit(BoxFit.contain, crop.size, size);
    canvas.drawImageRect(
      src,
      crop,
      Alignment.bottomCenter.inscribe(fitted.destination, Offset.zero & size),
      Paint()..filterQuality = FilterQuality.high,
    );
  }

  @override
  bool shouldRepaint(_BilliePainter old) =>
      image != old.image ||
      pose != old.pose ||
      transparentBackground != old.transparentBackground;
}