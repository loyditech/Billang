import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/app_helpers.dart';
import '../../core/widgets/billang_widgets.dart';
import '../../core/widgets/billie_artwork.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    required this.client,
    required this.room,
    super.key,
  });

  final SupabaseClient client;
  final Map<String, dynamic> room;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _loading = true;
  String? _error;
  num _totalOwed = 0;
  num _totalPending = 0;
  List<dynamic> _bills = [];

  SupabaseClient get _client => widget.client;
  User? get _user => _client.auth.currentUser;
  bool get _isCollector => widget.room['collector_id'] == _user?.id;

  String get _firstName {
    final raw =
        (_user?.userMetadata?['display_name'] as String?)?.trim() ?? 'Roommate';
    return raw.split(RegExp(r'\s+')).first;
  }

  String get _initials {
    final raw =
        (_user?.userMetadata?['display_name'] as String?)?.trim() ?? 'RM';
    final parts = raw.split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return raw.substring(0, raw.length >= 2 ? 2 : 1).toUpperCase();
  }

  @override
  void initState() {
    super.initState();
    _fetchSummary();
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.room['id'] != widget.room['id']) {
      _fetchSummary();
    }
  }

  Future<void> _fetchSummary() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final raw = await _client.rpc<dynamic>(
        'billang_home_summary',
        params: {'target_room': widget.room['id']},
      );
      if (!mounted) return;
      final data = Map<String, dynamic>.from(raw as Map);
      final rawBills = data['bills'] as List<dynamic>? ?? [];
      setState(() {
        _totalOwed = (data['total_owed'] as num?) ?? 0;
        _totalPending = (data['total_pending'] as num?) ?? 0;
        _bills = rawBills
            .map((item) => Map<String, dynamic>.from(item as Map))
            .toList();
      });
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not load bills. Pull down to retry.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Map<String, dynamic>? get _urgentBill {
    for (final rawBill in _bills) {
      final bill = rawBill as Map<String, dynamic>;
      final left = (bill['left_amount'] as num?) ?? 0;
      final pending = (bill['pending_amount'] as num?) ?? 0;
      final paidToLandlord = bill['paid_to_landlord_at'] != null;
      if (!paidToLandlord && (left - pending) > 0) {
        return bill;
      }
    }
    return null;
  }

  Future<void> _openCreateBillSheet() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: BillangColors.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _CreateBillSheet(
        client: _client,
        roomId: widget.room['id'] as String,
      ),
    );
    if (created == true) {
      await _fetchSummary();
    }
  }

  Future<void> _openRecordPaymentSheet(Map<String, dynamic> bill) async {
    final left = (bill['left_amount'] as num?) ?? 0;
    final pending = (bill['pending_amount'] as num?) ?? 0;
    final recordable = left - pending;

    if (recordable <= 0) {
      showBillangNotice(
        context,
        pending > 0
            ? 'Your payment is already waiting for collector confirmation.'
            : 'Your share for ${bill['title']} is already settled!',
      );
      return;
    }

    final recorded = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: BillangColors.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _RecordPaymentSheet(
        client: _client,
        bill: bill,
        maxAmount: recordable,
        isCollector: _isCollector,
      ),
    );
    if (recorded == true) {
      await _fetchSummary();
    }
  }

  String _formatHeaderDate(DateTime date) {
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
    return '${weekdays[date.weekday - 1]}, ${months[date.month - 1]} ${date.day}';
  }

  String _formatShortDate(String isoDate) {
    final dt = DateTime.parse(isoDate);
    return _formatHeaderDate(dt);
  }

  int _daysUntil(String isoDate) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime.parse(isoDate);
    return target.difference(today).inDays;
  }

  @override
  Widget build(BuildContext context) {
    final urgent = _urgentBill;

    return RefreshIndicator(
      color: BillangColors.teal,
      onRefresh: _fetchSummary,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hi, $_firstName!',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.6,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${widget.room['name']} · ${_formatHeaderDate(DateTime.now())}',
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: BillangColors.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: BillangColors.mint,
                  shape: BoxShape.circle,
                  border: Border.all(color: BillangColors.ink, width: 2),
                ),
                alignment: Alignment.center,
                child: Text(
                  _initials,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                    color: BillangColors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _BillieReminderCard(
            urgentBill: urgent,
            daysUntil:
                urgent != null ? _daysUntil(urgent['due_date'] as String) : 0,
            onRecordTap:
                urgent != null ? () => _openRecordPaymentSheet(urgent) : null,
          ),
          const SizedBox(height: 14),
          BillangCard(
            color: BillangColors.teal,
            boldBorder: true,
            raised: true,
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'You still owe',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  formatPeso(_totalOwed),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 38,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1,
                    height: 1.1,
                  ),
                ),
                if (_totalPending > 0) ...[
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.access_time_rounded,
                          size: 15,
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          "${formatPeso(_totalPending)} is waiting for confirmation and isn't counted yet",
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Current bills',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              if (_isCollector)
                FilledButton.icon(
                  onPressed: _openCreateBillSheet,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('New Bill'),
                  style: FilledButton.styleFrom(
                    backgroundColor: BillangColors.teal,
                    foregroundColor: Colors.white,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    minimumSize: const Size(0, 34),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: CircularProgressIndicator(color: BillangColors.teal),
              ),
            )
          else if (_error != null)
            BillangCard(
              child: Column(
                children: [
                  Text(_error!,
                      style: const TextStyle(color: BillangColors.muted)),
                  const SizedBox(height: 10),
                  BillangButton(
                    label: 'Retry',
                    onPressed: _fetchSummary,
                    height: 42,
                  ),
                ],
              ),
            )
          else if (_bills.isEmpty)
            BillangCard(
              padding: const EdgeInsets.all(20),
              child: Text(
                _isCollector
                    ? 'No active bills yet. Tap "+ New Bill" to add one and split it equally with your roommates.'
                    : 'No bills posted yet. Your collector will add upcoming room bills here.',
                style: const TextStyle(color: BillangColors.muted, height: 1.4),
              ),
            )
          else
            for (final rawBill in _bills) ...[
              _BillTile(
                bill: rawBill as Map<String, dynamic>,
                formattedDate: _formatShortDate(rawBill['due_date'] as String),
                daysUntil: _daysUntil(rawBill['due_date'] as String),
                onTap: () => _openRecordPaymentSheet(rawBill),
              ),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }
}

class _BillieReminderCard extends StatelessWidget {
  const _BillieReminderCard({
    required this.urgentBill,
    required this.daysUntil,
    required this.onRecordTap,
  });

  final Map<String, dynamic>? urgentBill;
  final int daysUntil;
  final VoidCallback? onRecordTap;

  @override
  Widget build(BuildContext context) {
    final bill = urgentBill;
    final num toContribute = bill == null
        ? 0
        : ((bill['left_amount'] as num) - (bill['pending_amount'] as num));

    final String message;
    if (bill == null) {
      message =
          'Walang pending na bayarin! All your shares are settled or waiting for confirmation.';
    } else {
      final duePhrase = daysUntil < 0
          ? 'is overdue by ${daysUntil.abs()} day${daysUntil.abs() == 1 ? '' : 's'}'
          : daysUntil == 0
              ? 'is due today'
              : 'is due in $daysUntil day${daysUntil == 1 ? '' : 's'}';
      message =
          '${bill['title']} $duePhrase. You still have ${formatPeso(toContribute)} to contribute.';
    }

    return BillangCard(
      color: BillangColors.goldSoft,
      boldBorder: true,
      raised: true,
      padding: const EdgeInsets.fromLTRB(10, 12, 12, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          const SizedBox(
            width: 112,
            height: 158,
            child: BillieArtwork(
              pose: BilliePose.calendar,
              transparentBackground: true,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: BillangColors.paper,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: BillangColors.ink, width: 2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'PAALALA NI BILLIE',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                      color: BillangColors.teal,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    message,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      height: 1.32,
                      color: BillangColors.ink,
                    ),
                  ),
                  if (bill != null && onRecordTap != null) ...[
                    const SizedBox(height: 12),
                    BillangButton(
                      label: 'Record ${formatPeso(toContribute)}',
                      onPressed: onRecordTap,
                      height: 40,
                      fontSize: 14,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BillTile extends StatelessWidget {
  const _BillTile({
    required this.bill,
    required this.formattedDate,
    required this.daysUntil,
    required this.onTap,
  });

  final Map<String, dynamic> bill;
  final String formattedDate;
  final int daysUntil;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final category = bill['category'] as String;
    final title = bill['title'] as String;
    final share = (bill['share_amount'] as num?) ?? 0;
    final left = (bill['left_amount'] as num?) ?? 0;
    final pending = (bill['pending_amount'] as num?) ?? 0;
    final paidToLandlord = bill['paid_to_landlord_at'] != null;

    final StatusPill statusPill;
    if (paidToLandlord) {
      statusPill = const StatusPill(
        label: 'Paid to landlord',
        icon: Icons.check_rounded,
        backgroundColor: BillangColors.teal,
        foregroundColor: Colors.white,
      );
    } else if (pending > 0) {
      statusPill = StatusPill(
        label: '${formatPeso(pending)} pending',
        icon: Icons.access_time_rounded,
        backgroundColor: BillangColors.goldSoft,
        foregroundColor: const Color(0xFF7A5600),
      );
    } else if (left <= 0) {
      statusPill = const StatusPill(
        label: 'Share settled',
        icon: Icons.check_circle_outline_rounded,
        backgroundColor: BillangColors.mint,
        foregroundColor: BillangColors.teal,
      );
    } else {
      final dueText = daysUntil < 0
          ? 'Overdue'
          : daysUntil == 0
              ? 'Due today'
              : 'Due in $daysUntil day${daysUntil == 1 ? '' : 's'}';
      statusPill = StatusPill(
        label: dueText,
        icon: Icons.access_time_rounded,
        backgroundColor: BillangColors.goldSoft,
        foregroundColor: const Color(0xFF7A5600),
      );
    }

    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: BillangCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            CategoryBadge(category: category),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${paidToLandlord ? 'Paid' : 'Due'} $formattedDate ·\nyour share ${formatPeso(share)}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: BillangColors.muted,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${formatPeso(paidToLandlord ? 0 : left)} left',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                statusPill,
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CreateBillSheet extends StatefulWidget {
  const _CreateBillSheet({required this.client, required this.roomId});

  final SupabaseClient client;
  final String roomId;

  @override
  State<_CreateBillSheet> createState() => _CreateBillSheetState();
}

class _CreateBillSheetState extends State<_CreateBillSheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController(text: 'Electricity');
  final _amountController = TextEditingController();
  String _category = 'electricity';
  DateTime _dueDate = DateTime.now().add(const Duration(days: 3));
  bool _saving = false;

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.client.rpc<dynamic>(
        'create_billang_bill',
        params: {
          'target_room': widget.roomId,
          'bill_category': _category,
          'bill_title': _titleController.text.trim(),
          'bill_total': num.parse(_amountController.text.trim()),
          'bill_due_date': _dueDate.toIso8601String().split('T').first,
        },
      );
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
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Add a new bill',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            const Text(
              'Divided equally among everyone currently in the room.',
              style: TextStyle(fontSize: 13, color: BillangColors.muted),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                for (final item in [
                  ('electricity', 'Electricity'),
                  ('wifi', 'Wi-Fi'),
                  ('water', 'Water'),
                  ('other', 'Other'),
                ])
                  ChoiceChip(
                    label: Text(item.$2),
                    selected: _category == item.$1,
                    selectedColor: BillangColors.mint,
                    onSelected: (_) {
                      setState(() {
                        _category = item.$1;
                        if (item.$1 != 'other') _titleController.text = item.$2;
                      });
                    },
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _titleController,
              decoration: const InputDecoration(labelText: 'Bill name'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Enter a bill name' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Total bill amount (₱)',
                hintText: '1000',
              ),
              validator: (v) {
                final parsed = num.tryParse(v?.trim() ?? '');
                if (parsed == null || parsed <= 0) return 'Enter a valid amount';
                return null;
              },
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _dueDate,
                  firstDate: DateTime.now().subtract(const Duration(days: 30)),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                );
                if (picked != null) setState(() => _dueDate = picked);
              },
              icon: const Icon(Icons.calendar_today_rounded, size: 16),
              label: Text(
                'Due date: ${_dueDate.toIso8601String().split('T').first}',
              ),
            ),
            const SizedBox(height: 18),
            BillangButton(
              label: _saving ? 'Splitting bill…' : 'Create & split equally',
              onPressed: _saving ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _RecordPaymentSheet extends StatefulWidget {
  const _RecordPaymentSheet({
    required this.client,
    required this.bill,
    required this.maxAmount,
    required this.isCollector,
  });

  final SupabaseClient client;
  final Map<String, dynamic> bill;
  final num maxAmount;
  final bool isCollector;

  @override
  State<_RecordPaymentSheet> createState() => _RecordPaymentSheetState();
}

class _RecordPaymentSheetState extends State<_RecordPaymentSheet> {
  late final _amountController = TextEditingController(
    text: widget.maxAmount % 1 == 0
        ? widget.maxAmount.toInt().toString()
        : widget.maxAmount.toStringAsFixed(2),
  );
  bool _saving = false;

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = num.tryParse(_amountController.text.trim());
    if (amount == null || amount <= 0 || amount > widget.maxAmount) {
      showBillangNotice(
        context,
        'Enter an amount up to ${formatPeso(widget.maxAmount)}.',
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await widget.client.rpc<dynamic>(
        'record_bill_payment',
        params: {
          'target_bill': widget.bill['id'],
          'pay_amount': amount,
        },
      );
      if (mounted) Navigator.of(context).pop(true);
    } on PostgrestException catch (e) {
      if (mounted) showBillangNotice(context, e.message);
    } catch (_) {
      if (mounted) showBillangNotice(context, 'Could not record payment.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Record payment · ${widget.bill['title']}',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          Text(
            widget.isCollector
                ? 'As collector, your contribution is confirmed immediately.'
                : 'Your payment will show as pending until your collector confirms it.',
            style: const TextStyle(fontSize: 13, color: BillangColors.muted),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Amount to pay (max ${formatPeso(widget.maxAmount)})',
            ),
          ),
          const SizedBox(height: 18),
          BillangButton(
            label: _saving ? 'Saving…' : 'Confirm payment entry',
            onPressed: _saving ? null : _submit,
          ),
        ],
      ),
    );
  }
}