import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'app_theme.dart';

/// Signature Billang card with optional thick ink border and hard drop shadow.
class BillangCard extends StatelessWidget {
  const BillangCard({
    required this.child,
    this.color = BillangColors.paper,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 20,
    this.boldBorder = false,
    this.raised = false,
    super.key,
  });

  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final bool boldBorder;
  final bool raised;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: boldBorder ? BillangColors.ink : BillangColors.borderSoft,
          width: boldBorder ? 2.2 : 1.2,
        ),
        boxShadow: raised
            ? const [
                BoxShadow(
                  color: BillangColors.ink,
                  offset: Offset(0, 3),
                  blurRadius: 0,
                ),
              ]
            : null,
      ),
      child: child,
    );
  }
}

/// Primary action button used across auth, dialogs, and Billie's reminder card.
class BillangButton extends StatelessWidget {
  const BillangButton({
    required this.label,
    required this.onPressed,
    this.height = 48,
    this.fontSize = 15,
    this.compact = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final double height;
  final double fontSize;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: compact ? null : double.infinity,
      height: height,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: BillangColors.teal,
          foregroundColor: Colors.white,
          padding: compact
              ? const EdgeInsets.symmetric(horizontal: 22)
              : const EdgeInsets.symmetric(horizontal: 16),
          side: const BorderSide(color: BillangColors.ink, width: 2),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w800,
          ),
        ),
        child: Text(label),
      ),
    );
  }
}

/// Reusable pill badge (e.g., "Due in 3 days", "₱100 pending", "Paid to landlord").
class StatusPill extends StatelessWidget {
  const StatusPill({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.icon,
    super.key,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: foregroundColor),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: foregroundColor,
            ),
          ),
        ],
      ),
    );
  }
}

/// Category icon box matching Electricity (gold), Wi-Fi (cyan), Water (mint).
class CategoryBadge extends StatelessWidget {
  const CategoryBadge({required this.category, super.key});

  final String category;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color bg, Color fg) = switch (category) {
      'electricity' => (
          Icons.bolt_rounded,
          BillangColors.gold,
          BillangColors.ink,
        ),
      'wifi' => (
          Icons.wifi_rounded,
          BillangColors.cyan,
          BillangColors.ink,
        ),
      'water' => (
          Icons.water_drop_outlined,
          BillangColors.mint,
          BillangColors.teal,
        ),
      _ => (
          Icons.receipt_long_rounded,
          const Color(0xFFFFEDB9),
          BillangColors.ink,
        ),
    };

    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: BillangColors.ink, width: 1.6),
      ),
      child: Icon(icon, color: fg, size: 24),
    );
  }
}

/// Renders specific poses from `assets/images/billie_character_sheet.png`.
enum BilliePose { wave, calendar }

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
  ui.Image? _image;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final bytes = await rootBundle.load('assets/images/billie_character_sheet.png');
    final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    codec.dispose();
    if (!mounted) {
      frame.image.dispose();
      return;
    }
    setState(() => _image = frame.image);
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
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
    // Top-left quadrant = waving hello; Top-right quadrant = calendar reminder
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
      image != old.image || pose != old.pose;
}

/// Shared 5-tab navigation bar across the entire app.
class BillangBottomNav extends StatelessWidget {
  const BillangBottomNav({
    required this.currentIndex,
    required this.onSelect,
    super.key,
  });

  final int currentIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.home_outlined, Icons.home_rounded, 'Home'),
      (Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Bills'),
      (Icons.bolt_outlined, Icons.bolt_rounded, 'Kuryente'),
      (Icons.notifications_none_rounded, Icons.notifications_rounded, 'Paalala'),
      (Icons.people_outline_rounded, Icons.people_rounded, 'Room'),
    ];

    return Container(
      decoration: const BoxDecoration(
        color: BillangColors.paper,
        border: Border(top: BorderSide(color: BillangColors.borderSoft, width: 1.2)),
      ),
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          for (var i = 0; i < items.length; i++)
            _NavItem(
              icon: currentIndex == i ? items[i].$2 : items[i].$1,
              label: items[i].$3,
              selected: currentIndex == i,
              onTap: () => onSelect(i),
            ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              decoration: BoxDecoration(
                color: selected ? BillangColors.mint : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Icon(
                icon,
                size: 22,
                color: selected ? BillangColors.teal : BillangColors.muted,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? BillangColors.teal : BillangColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}