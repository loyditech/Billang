import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';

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