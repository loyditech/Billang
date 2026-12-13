import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/app_helpers.dart';
import '../../core/widgets/billang_widgets.dart';
import '../reminders/reminder_notifications.dart';

class NewBillScreen extends StatefulWidget {
  const NewBillScreen({required this.client, required this.room, super.key});

  final SupabaseClient client;
  final Map<String, dynamic> room;

  @override
  State<NewBillScreen> createState() => _NewBillScreenState();
}

class _NewBillScreenState extends State<NewBillScreen> {
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();
  String _category = 'electricity';
  DateTime _dueDate = DateTime.now().add(const Duration(days: 1));
  bool _loadingMembers = true;
  bool _saving = false;
  var _members = <dynamic>[];
  var _selectedIds = <String>{};

  static const _categories = [
    (
      id: 'electricity',
      label: 'Electricity',
      icon: Icons.bolt_rounded,
      color: BillangColors.electricityIcon,
    ),
    (
      id: 'water',
      label: 'Water',
      icon: Icons.water_drop_outlined,
      color: BillangColors.waterIcon,
    ),
    (
      id: 'wifi',
      label: 'Wi-Fi',
      icon: Icons.wifi_rounded,
      color: BillangColors.wifiIcon,
    ),
    (
      id: 'other',
      label: 'Other',
      icon: Icons.receipt_long_rounded,
      color: BillangColors.otherIcon,
    ),
  ];

  static const _avatarColors = [
    BillangColors.gold,
    BillangColors.paper,
    Color(0xFFFFEDB9),
    Color(0xFFE9745B),
    BillangColors.cyan,
  ];

  @override
  void initState() {
    super.initState();
    _loadMembers();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _loadMembers() async {
    try {
      final dynamic raw = await widget.client.rpc<dynamic>(
        'billang_roster',
        params: {'target_room': widget.room['id']},
      );
      if (!mounted) return;
      final list = (raw as Iterable<dynamic>)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      setState(() {
        _members = list;
        _selectedIds = list.map((m) => m['member_id'].toString()).toSet();
        _loadingMembers = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMembers = false);
      showBillangNotice(context, 'Could not load room members.');
    }
  }

  num get _parsedAmount {
    final cleaned = _amountController.text.replaceAll(',', '').trim();
    return num.tryParse(cleaned) ?? 0;
  }

  String _formatDetailedPeso(num amount) {
    final fixed = amount.toStringAsFixed(2);
    final parts = fixed.split('.');
    final whole = parts[0].replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
    return '₱$whole.${parts[1]}';
  }

  String _formatFullDate(DateTime date) {
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${weekdays[date.weekday - 1]},${months[date.month - 1]} ${date.day},${date.year}';
  }

  String _initialsFor(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.substring(0, name.length >= 2 ? 2 : 1).toUpperCase();
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: DateTime.now().subtract(const Duration(days: 30)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() => _dueDate = picked);
    }
  }

  Future<void> _submit() async {
    if (_saving) return;
    final title = _titleController.text.trim();
    final total = _parsedAmount;

    if (title.isEmpty) {
      showBillangNotice(context, 'Enter a bill name.');
      return;
    }
    if (total <= 0) {
      showBillangNotice(context, 'Enter a valid bill amount.');
      return;
    }
    if (_selectedIds.isEmpty) {
      showBillangNotice(context, 'Select at least one person to split with.');
      return;
    }

    setState(() => _saving = true);
    try {
      await widget.client.rpc<dynamic>(
        'create_billang_bill',
        params: {
          'target_room': widget.room['id'],
          'bill_category': _category,
          'bill_title': title,
          'bill_total': total,
          'bill_due_date': _dueDate.toIso8601String().split('T').first,
        },
      );
      refreshBillieReminders();
      if (mounted) Navigator.of(context).pop(true);
    } on PostgrestException catch (e) {
      if (mounted) showBillangNotice(context, e.message);
    } catch (_) {
      if (mounted) showBillangNotice(context, 'Could not create bill.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _parsedAmount;
    final splitCount = _selectedIds.length;
    final perPerson = splitCount > 0 ? total / splitCount : 0;

    return Scaffold(
      backgroundColor: BillangColors.cream,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 12, 20, 8),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: BillangColors.ink,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Text(
                        'New bill',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: BillangColors.ink,
                          fontFamily: 'Baloo 2',
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                    children: [
                      const Text(
                        'What kind of bill?',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: BillangColors.ink,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          for (var i = 0; i < _categories.length; i++) ...[
                            if (i > 0) const SizedBox(width: 8),
                            Expanded(
                              child: _CategoryOptionCard(
                                label: _categories[i].label,
                                icon: _categories[i].icon,
                                activeColor: _categories[i].color,
                                selected: _category == _categories[i].id,
                                onTap: () {
                                  setState(() {
                                    _category = _categories[i].id;
                                  });
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Bill name',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: BillangColors.ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _titleController,
                        textCapitalization: TextCapitalization.sentences,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: BillangColors.ink,
                        ),
                        decoration: InputDecoration(
                          hintText: 'e.g. Meralco, Dorm Rent, Drinking Water',
                          hintStyle: const TextStyle(
                            color: BillangColors.muted,
                            fontWeight: FontWeight.w500,
                          ),
                          filled: true,
                          fillColor: BillangColors.paper,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(
                              color: BillangColors.borderSoft,
                              width: 1.5,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(
                              color: BillangColors.teal,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        "Actual amount on the landlord's bill",
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: BillangColors.ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _amountController,
                        onChanged: (_) => setState(() {}),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          color: BillangColors.ink,
                        ),
                        decoration: InputDecoration(
                          prefixIcon: const Padding(
                            padding: EdgeInsets.only(left: 16, right: 8),
                            child: Text(
                              '₱',
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w900,
                                color: BillangColors.muted,
                              ),
                            ),
                          ),
                          prefixIconConstraints: const BoxConstraints(
                            minWidth: 0,
                            minHeight: 0,
                          ),
                          hintText: '1,000.00',
                          hintStyle: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            color: BillangColors.muted.withValues(alpha: 0.45),
                          ),
                          filled: true,
                          fillColor: BillangColors.paper,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 16,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(18),
                            borderSide: const BorderSide(
                              color: BillangColors.teal,
                              width: 2,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(18),
                            borderSide: const BorderSide(
                              color: BillangColors.teal,
                              width: 2.5,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Due date',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: BillangColors.ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: _pickDueDate,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 15,
                          ),
                          decoration: BoxDecoration(
                            color: BillangColors.paper,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: BillangColors.borderSoft,
                              width: 1.5,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _formatFullDate(_dueDate),
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                  color: BillangColors.ink,
                                ),
                              ),
                              const Icon(
                                Icons.calendar_today_outlined,
                                size: 20,
                                color: BillangColors.muted,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Who is splitting it?',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: BillangColors.ink,
                            ),
                          ),
                          Text(
                            '$splitCount of ${_members.length} selected',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: BillangColors.muted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (_loadingMembers)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Center(
                            child: CircularProgressIndicator(
                              color: BillangColors.teal,
                            ),
                          ),
                        )
                      else
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final itemWidth = (constraints.maxWidth - 10) / 2;
                            return Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                for (var i = 0; i < _members.length; i++)
                                  SizedBox(
                                    width: itemWidth,
                                    child: _SplitMemberPill(
                                      name:
                                          (_members[i]['display_name']
                                                  as String)
                                              .split(RegExp(r'\s+'))
                                              .first,
                                      initials: _initialsFor(
                                        _members[i]['display_name'] as String,
                                      ),
                                      avatarColor:
                                          _avatarColors[i %
                                              _avatarColors.length],
                                      selected: _selectedIds.contains(
                                        _members[i]['member_id'].toString(),
                                      ),
                                      onTap: () {
                                        final id = _members[i]['member_id']
                                            .toString();
                                        setState(() {
                                          if (_selectedIds.contains(id)) {
                                            if (_selectedIds.length > 1) {
                                              _selectedIds.remove(id);
                                            }
                                          } else {
                                            _selectedIds.add(id);
                                          }
                                        });
                                      },
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      const SizedBox(height: 18),
                      BillangCard(
                        color: BillangColors.teal,
                        boldBorder: true,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 18,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Equal split',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${_formatDetailedPeso(total)} ÷ $splitCount${splitCount == 1 ? ' person' : ' people'}',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  _formatDetailedPeso(perPerson),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 28,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.5,
                                    height: 1.1,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                const Text(
                                  'each',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  child: BillangButton(
                    label: _saving ? 'Creating bill…' : 'Create bill and split',
                    height: 54,
                    fontSize: 16,
                    onPressed: _saving ? null : _submit,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryOptionCard extends StatelessWidget {
  const _CategoryOptionCard({
    required this.label,
    required this.icon,
    required this.activeColor,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color activeColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
        decoration: BoxDecoration(
          color: selected ? activeColor : BillangColors.paper,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? BillangColors.ink : BillangColors.borderSoft,
            width: selected ? 2.2 : 1.3,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 24, color: BillangColors.ink),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: BillangColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SplitMemberPill extends StatelessWidget {
  const _SplitMemberPill({
    required this.name,
    required this.initials,
    required this.avatarColor,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final String initials;
  final Color avatarColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? BillangColors.mint : BillangColors.paper,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? BillangColors.teal : BillangColors.borderSoft,
            width: selected ? 1.8 : 1.3,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: avatarColor,
                shape: BoxShape.circle,
                border: Border.all(color: BillangColors.ink, width: 1.5),
              ),
              alignment: Alignment.center,
              child: Text(
                initials,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: BillangColors.ink,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: BillangColors.ink,
                ),
              ),
            ),
            if (selected)
              const Icon(
                Icons.check_rounded,
                size: 18,
                color: BillangColors.teal,
              ),
          ],
        ),
      ),
    );
  }
}
