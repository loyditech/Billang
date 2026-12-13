import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

class BillangCard extends StatelessWidget {
  const BillangCard({
    required this.child,
    this.color = BillangColors.paper,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 20,
    this.boldBorder = false,
    this.borderColor,
    this.raised = false,
    super.key,
  });

  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final bool boldBorder;
  final Color? borderColor;
  final bool raised;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color:
              borderColor ??
              (boldBorder ? BillangColors.ink : BillangColors.borderSoft),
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

class BillangButton extends StatelessWidget {
  const BillangButton({
    required this.label,
    required this.onPressed,
    this.height = 48,
    this.fontSize = 15,
    this.compact = false,
    this.backgroundColor = BillangColors.teal,
    this.borderColor = BillangColors.ink,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final double height;
  final double fontSize;
  final bool compact;
  final Color backgroundColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: compact ? null : double.infinity,
      height: height,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: backgroundColor,
          foregroundColor: Colors.white,
          padding: compact
              ? const EdgeInsets.symmetric(horizontal: 22)
              : const EdgeInsets.symmetric(horizontal: 16),
          side: BorderSide(color: borderColor, width: 2),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w800),
        ),
        child: Text(label),
      ),
    );
  }
}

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

class CategoryBadge extends StatelessWidget {
  const CategoryBadge({
    required this.category,
    this.backgroundColor,
    this.foregroundColor = BillangColors.ink,
    super.key,
  });

  final String category;
  final Color? backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color bg) = switch (category) {
      'electricity' => (Icons.bolt_rounded, BillangColors.electricityIcon),
      'wifi' => (Icons.wifi_rounded, BillangColors.wifiIcon),
      'water' => (Icons.water_drop_outlined, BillangColors.waterIcon),
      _ => (Icons.receipt_long_rounded, BillangColors.otherIcon),
    };

    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: backgroundColor ?? bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: foregroundColor, width: 1.6),
      ),
      child: Icon(icon, color: foregroundColor, size: 24),
    );
  }
}
