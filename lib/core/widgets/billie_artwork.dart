import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

enum BilliePose { wave, calendar, overdue, paid }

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
      _image = _cachedSheet;
      return;
    }

    _loadingFuture ??= _decodeAsset();
    final decoded = await _loadingFuture!;
    _cachedSheet = decoded;

    if (!mounted) return;
    setState(() => _image = decoded);
  }

  static Future<ui.Image> _decodeAsset() async {
    final bytes = await rootBundle.load(
      'assets/images/billie_character_sheet.png',
    );
    final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    codec.dispose();

    final rawImage = frame.image;
    final byteData = await rawImage.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    if (byteData == null) return rawImage;

    final width = rawImage.width;
    final height = rawImage.height;
    final pixels = byteData.buffer.asUint8List();
    final halfW = width ~/ 2;
    final cropH = (height * 0.48).toInt();

    // Flood-fill the outer background inside each pose's crop bounds so
    // interior whites (collar, eyes, calendar) stay white.
    void clearOuterWhite(int minX, int maxX, int minY, int maxY) {
      final visited = Uint8List(width * height);
      final queue = Queue<int>();

      // Light, low-saturation pixels count as background.
      bool isBackground(int idx) {
        final p = idx * 4;
        final r = pixels[p], g = pixels[p + 1], b = pixels[p + 2];
        final hi = math.max(r, math.max(g, b));
        final lo = math.min(r, math.min(g, b));
        return lo > 215 && (hi - lo) < 20;
      }

      void enqueue(int x, int y) {
        if (x < minX || x >= maxX || y < minY || y >= maxY) return;
        final idx = y * width + x;
        if (visited[idx] == 1) return;
        visited[idx] = 1;
        if (isBackground(idx)) queue.add(idx);
      }

      // Seed from a band, not a single pixel line, so a frame or gutter
      // at the edge doesn't block the fill.
      const band = 24;
      for (var d = 0; d < band; d++) {
        for (var x = minX; x < maxX; x++) {
          enqueue(x, minY + d);
          enqueue(x, maxY - 1 - d);
        }
        for (var y = minY; y < maxY; y++) {
          enqueue(minX + d, y);
          enqueue(maxX - 1 - d, y);
        }
      }

      while (queue.isNotEmpty) {
        final idx = queue.removeFirst();
        final p = idx * 4;
        // Zero RGB as well as alpha: the engine treats these pixels as
        // premultiplied, so white RGB with alpha 0 would still paint white.
        pixels[p] = 0;
        pixels[p + 1] = 0;
        pixels[p + 2] = 0;
        pixels[p + 3] = 0;
        final x = idx % width;
        final y = idx ~/ width;
        enqueue(x - 1, y);
        enqueue(x + 1, y);
        enqueue(x, y - 1);
        enqueue(x, y + 1);
      }
    }

    clearOuterWhite(4, halfW - 4, 4, cropH - 4);
    clearOuterWhite(halfW + 4, width - 4, 4, cropH - 4);

    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      width,
      height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    rawImage.dispose();
    return completer.future;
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

    // Each pose occupies one quadrant of the character sheet.
    final crop = switch (pose) {
      BilliePose.wave => Rect.fromLTWH(
        0,
        0,
        src.width * 0.5,
        src.height * 0.48,
      ),
      BilliePose.calendar => Rect.fromLTWH(
        src.width * 0.5,
        0,
        src.width * 0.5,
        src.height * 0.48,
      ),
      BilliePose.overdue => Rect.fromLTWH(
        0,
        src.height * 0.51,
        src.width * 0.5,
        src.height * 0.49,
      ),
      BilliePose.paid => Rect.fromLTWH(
        src.width * 0.5,
        src.height * 0.51,
        src.width * 0.5,
        src.height * 0.49,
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
