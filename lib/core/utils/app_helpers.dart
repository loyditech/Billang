import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';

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