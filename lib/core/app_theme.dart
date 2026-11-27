import 'package:material_ui/material_ui.dart';

class BillangColors {
  static const cream = Color(0xFFFBF5E9);
  static const teal = Color(0xFF117C76);
  static const ink = Color(0xFF321C17);
  static const gold = Color(0xFFFFBF29);
  static const goldSoft = Color(0xFFFFF7DC);
  static const mint = Color(0xFFDCEDE6);
  static const cyan = Color(0xFF1AA7C2);
  static const paper = Color(0xFFFFFCF6);
  static const muted = Color(0xFF74665C);
  static const borderSoft = Color(0xFFE7DEC8);
}

void showBillangNotice(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
      backgroundColor: BillangColors.ink,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}

String formatPeso(num amount) {
  final isWhole = amount % 1 == 0;
  final formatted = isWhole
      ? amount.toInt().toString()
      : amount.toStringAsFixed(2);
  return '₱ $formatted';
}