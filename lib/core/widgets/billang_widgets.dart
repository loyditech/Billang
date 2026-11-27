import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';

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