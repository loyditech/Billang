import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/utils/app_helpers.dart';
import '../../core/widgets/billang_bottom_nav.dart';
import '../../core/widgets/billang_widgets.dart';
import '../reminders/reminder_notifications.dart';

typedef _Row = Map<String, dynamic>;

class RoommateBillScreen extends StatefulWidget {
  const RoommateBillScreen({
    required this.client,
    required this.bill,
    required this.room,
    required this.dueLabel,
    required this.onSelectTab,
    this.openContribution = false,
    super.key,
  });

  final SupabaseClient client;
  final Map<String, dynamic> bill;
  final Map<String, dynamic> room;
  final String dueLabel;
  final ValueChanged<int> onSelectTab;
  final bool openContribution;

  @override
  State<RoommateBillScreen> createState() => _RoommateBillScreenState();
}

class _RoommateBillScreenState extends State<RoommateBillScreen> {
  late Future<
    ({
      List<_Row> shares,
      List<_Row> roster,
      num pending,
      num? lastRejected,
      String? rejectionReason,
      bool paid,
    })
  >
  details = load();

  late final Timer _timer;
  bool _refreshing = false;
  bool _openedContribution = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (ModalRoute.of(context)?.isCurrent == true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _refresh();
      }
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    final previous = details;
    try {
      final before = await previous;
      final after = await load();
      if (!mounted || previous != details) return;
      num confirmed(List<_Row> shares) =>
          shares
              .where((s) => s['user_id'] == userId)
              .firstOrNull?['confirmed_amount'] ??
          0;
      final change = confirmed(after.shares) - confirmed(before.shares);
      setState(() => details = Future.value(after));
      if (change > 0 && ModalRoute.of(context)?.isCurrent == true) {
        showBillangNotice(
          context,
          "Your collector confirmed ${_peso(change)} for ${widget.bill['title']}.",
        );
      }
    } catch (_) {
      // Keep the last successful snapshot during a temporary network outage.
    } finally {
      _refreshing = false;
    }
  }

  String get billId => widget.bill['id'] as String;
  String? get userId => widget.client.auth.currentUser?.id;

  Future<
    ({
      List<_Row> shares,
      List<_Row> roster,
      num pending,
      num? lastRejected,
      String? rejectionReason,
      bool paid,
    })
  >
  load() async {
    final bill = await widget.client
        .from('bills')
        .select(
          'paid_to_landlord_at,bill_shares(user_id,share_amount,confirmed_amount),bill_payments(*)',
        )
        .eq('id', billId)
        .single();
    final roster = await widget.client.rpc<List<_Row>>(
      'billang_roster',
      params: {'target_room': widget.room['id'] ?? widget.room['room_id']},
    );
    final payments = List<_Row>.from(bill['bill_payments']).where(
      (payment) =>
          payment['user_id'] == userId && payment['status'] == 'pending',
    );
    final history =
        List<_Row>.from(
          bill['bill_payments'],
        ).where((row) => row['user_id'] == userId).toList()..sort(
          (a, b) =>
              (b['created_at'] as String).compareTo(a['created_at'] as String),
        );
    final latest = history.firstOrNull;
    return (
      rejectionReason: latest?['rejection_reason'] as String?,
      lastRejected: latest?['status'] == 'rejected'
          ? latest!['amount'] as num
          : null,
      shares: List<_Row>.from(bill['bill_shares'] as List),
      roster: roster,
      pending: payments.fold<num>(
        0,
        (sum, row) => sum + (row['amount'] as num),
      ),
      paid: bill['paid_to_landlord_at'] != null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.bill['title'] as String;
    final category = widget.bill['category'] as String;
    final total = widget.bill['total_amount'] as num;
    final collector = widget.room['collector_id'];
    return _RoommateTheme(
      child: Scaffold(
        backgroundColor: _cream,
        appBar: AppBar(
          backgroundColor: _cream,
          foregroundColor: _ink,
          surfaceTintColor: Colors.transparent,
          toolbarHeight: 76,
          leadingWidth: 60,
          leading: const Padding(
            padding: EdgeInsets.only(left: 4, top: 12),
            child: BackButton(),
          ),
          titleSpacing: 0,
          title: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _screenTitle,
                ),
                const Text('Actual bill', style: _caption),
              ],
            ),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 24, top: 12),
              child: CategoryBadge(
                category: category,
                backgroundColor: category == 'electricity' ? _gold : null,
                foregroundColor: _ink,
              ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: ColoredBox(
            color: _paper,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: BillangBottomNav(
                currentIndex: 1,
                backgroundColor: _paper,
                borderColor: _border,
                selectedColor: _teal,
                selectionColor: _mint,
                onSelect: (tab) {
                  Navigator.pop(context);
                  widget.onSelectTab(tab);
                },
              ),
            ),
          ),
        ),
        body: FutureBuilder(
          future: details,
          builder: (context, snapshot) {
            if (!snapshot.hasData &&
                snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final data = snapshot.data;
            if (data == null) {
              return Center(
                child: TextButton(
                  onPressed: () => setState(() => details = load()),
                  child: const Text('Could not load this bill. Retry'),
                ),
              );
            }
            final names = {
              for (final member in data.roster)
                member['member_id']: member['display_name'] as String,
            };
            final collectorName =
                names[collector]?.split(RegExp(r'\s+')).first ??
                'your collector';
            final mine = data.shares
                .where((row) => row['user_id'] == userId)
                .firstOrNull;
            final share = mine?['share_amount'] as num? ?? 0;
            final confirmed = mine?['confirmed_amount'] as num? ?? 0;
            final owed = (share - confirmed).clamp(0, share);
            final recordable = ((owed - data.pending) * 100).round().clamp(
              0,
              (share * 100).round(),
            );
            final collected = data.shares.fold<num>(
              0,
              (sum, row) => sum + (row['confirmed_amount'] as num),
            );
            final remaining = (total - collected).clamp(0, total);
            final rosterOrder = names.keys.toList();
            final shares = [...data.shares]
              ..sort((a, b) {
                if (a['user_id'] == b['user_id']) return 0;
                if (a['user_id'] == collector) return -1;
                if (b['user_id'] == collector) return 1;
                if (a['user_id'] == userId) return 1;
                if (b['user_id'] == userId) return -1;
                return rosterOrder
                    .indexOf(a['user_id'])
                    .compareTo(rosterOrder.indexOf(b['user_id']));
              });
            Future<void> recordContribution() async {
              final submitted = await Navigator.push<bool>(
                context,
                MaterialPageRoute(
                  builder: (_) => RoommateContributionScreen(
                    onRecord: (amount, method, reference) async {
                      await widget.client.rpc<String>(
                        'record_bill_contribution',
                        params: {
                          'target_bill': billId,
                          'pay_amount': amount,
                          'pay_method': method,
                          'pay_reference': reference,
                        },
                      );
                      refreshBillieReminders();
                    },

                    category: category,
                    title: title,
                    dueLabel: widget.dueLabel,
                    owed: owed,
                    available: recordable.toInt(),
                    collector: collectorName,
                  ),
                ),
              );
              if (submitted == true && mounted) {
                setState(() => details = load());
                showBillangNotice(
                  this.context,
                  'Contribution sent to $collectorName for confirmation.',
                );
              }
            }

            if (widget.openContribution &&
                !_openedContribution &&
                snapshot.connectionState == ConnectionState.done &&
                !data.paid &&
                recordable > 0) {
              _openedContribution = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && ModalRoute.of(context)?.isCurrent == true) {
                  recordContribution();
                }
              });
            }
            return Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                    children: [
                      _BillSummary(
                        total: total,
                        collected: collected,
                        remaining: remaining,
                        count: shares.length,
                        due: widget.dueLabel,
                        paid: data.paid,
                      ),
                      const SizedBox(height: 12),
                      Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: _teal,
                          border: Border.all(color: _teal),
                          borderRadius: BorderRadius.circular(22),
                        ),
                        foregroundDecoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: _teal),
                        ),
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _balance('Your share', share),
                              const SizedBox(width: 1),
                              _balance('Confirmed', confirmed),
                              _balance('You still owe', owed, highlight: true),
                            ],
                          ),
                        ),
                      ),
                      if (data.lastRejected != null && owed > 0)
                        Text(
                          'Your collector rejected your ${_peso(data.lastRejected!)} contribution.${data.rejectionReason == null ? '' : ' Reason: ${data.rejectionReason}.'} Check the payment details and record it again.',
                        ),
                      if (data.pending > 0) ...[
                        const SizedBox(height: 12),
                        BillangCard(
                          color: _goldSoft,
                          borderColor: _border,
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.schedule,
                                size: 20,
                                color: _brown,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${_peso(data.pending)} sent for confirmation',
                                      style: _label,
                                    ),
                                    Text(
                                      'Waiting for $collectorName to confirm. Your balance updates after confirmation.',
                                      style: _caption,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 19),
                      const Text('Who has paid', style: _heading),
                      const SizedBox(height: 10),
                      for (final (index, row) in shares.indexed)
                        _ShareRow(
                          name: names[row['user_id']] ?? 'Roommate',
                          self: row['user_id'] == userId,
                          collector: row['user_id'] == collector,
                          avatarFill: index.isEven ? _coral : _track,
                          paid: row['confirmed_amount'] as num,
                          share: row['share_amount'] as num,
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                  child: _PrimaryButton(
                    label: data.paid || owed == 0
                        ? 'Share settled'
                        : recordable == 0
                        ? 'Awaiting confirmation'
                        : 'Record contribution',
                    onPressed:
                        snapshot.connectionState != ConnectionState.done ||
                            data.paid ||
                            recordable == 0
                        ? null
                        : recordContribution,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

Widget _balance(String label, num value, {bool highlight = false}) => Expanded(
  child: Container(
    color: highlight ? _teal : _mint,
    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: _caption.copyWith(
            color: highlight ? Colors.white : _deep,
            fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
        Text(
          _peso(value),
          style: _heading.copyWith(
            fontSize: 20,
            height: 1.25,
            color: highlight ? Colors.white : _ink,
          ),
        ),
      ],
    ),
  ),
);

class _RoommateTheme extends StatelessWidget {
  const _RoommateTheme({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.apply(
          fontFamily: 'Inter',
          bodyColor: _ink,
          displayColor: _ink,
        ),
        primaryTextTheme: theme.primaryTextTheme.apply(fontFamily: 'Inter'),
      ),
      child: child,
    );
  }
}

class _ShareRow extends StatelessWidget {
  const _ShareRow({
    required this.name,
    required this.self,
    required this.collector,
    required this.avatarFill,
    required this.paid,
    required this.share,
  });
  final String name;
  final bool self;
  final bool collector;
  final Color avatarFill;
  final num paid;
  final num share;

  @override
  Widget build(BuildContext context) {
    final remaining = (share - paid).clamp(0, share);
    final words = name.trim().split(RegExp(r'\s+'));
    final initials =
        (words.length > 1
                ? words.take(2).map((w) => w.characters.first).join()
                : name.characters.take(2).join())
            .toUpperCase();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
        decoration: BoxDecoration(
          color: _paper,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: self ? _teal : _border,
            width: self ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                border: Border.all(color: _ink, width: 2),
                borderRadius: BorderRadius.circular(16),
                color: collector
                    ? _gold
                    : self
                    ? _mint
                    : avatarFill,
              ),
              child: Text(
                initials,
                style: _caption.copyWith(
                  color: _ink,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: _label,
                  children: [
                    TextSpan(text: self ? 'You' : name),
                    if (self && remaining > 0)
                      TextSpan(
                        text: ' · ${_peso(remaining)} to go',
                        style: _caption.copyWith(fontSize: 14),
                      ),
                    if (collector)
                      TextSpan(
                        text: ' · collector',
                        style: _caption.copyWith(fontSize: 14),
                      ),
                  ],
                ),
              ),
            ),
            Text(
              _peso(paid),
              style: _label.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(width: 10),
            Tooltip(
              message: remaining == 0
                  ? 'Settled'
                  : paid > 0
                  ? 'Partially confirmed'
                  : 'Unpaid',
              child: CircleAvatar(
                radius: 12,
                backgroundColor: paid > 0 || remaining == 0 ? _mint : _cream,
                child: Icon(
                  paid > 0 || remaining == 0 ? Icons.check : Icons.remove,
                  size: 13,
                  color: paid > 0 || remaining == 0 ? _deep : _muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RoommateContributionScreen extends StatefulWidget {
  const RoommateContributionScreen({
    required this.onRecord,
    super.key,
    required this.category,
    required this.title,
    required this.dueLabel,
    required this.owed,
    required this.available,
    required this.collector,
  });

  final Future<void> Function(num amount, String method, String reference)
  onRecord;
  final String category, title, dueLabel, collector;
  final num owed;
  final int available;

  @override
  State<RoommateContributionScreen> createState() => _ContributionScreenState();
}

class _ContributionScreenState extends State<RoommateContributionScreen> {
  final form = GlobalKey<FormState>();
  late final amount = TextEditingController(
    text: (widget.available / 100).toStringAsFixed(2),
  );
  final reference = TextEditingController();
  String method = 'GCash';
  bool submitting = false;

  @override
  void dispose() {
    amount.dispose();
    reference.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (submitting || !form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => submitting = true);
    try {
      await widget.onRecord(
        num.parse(amount.text.trim()),
        method.toLowerCase(),
        reference.text.trim(),
      );
      if (mounted) Navigator.pop(context, true);
    } on PostgrestException catch (error) {
      if (mounted) showBillangNotice(context, error.message);
    } catch (_) {
      if (mounted) {
        showBillangNotice(
          context,
          'Could not submit your contribution. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fieldLabel = _label.copyWith(
      fontSize: 13.5,
      height: 18 / 13.5,
      fontWeight: FontWeight.w600,
    );
    final amountBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: const BorderSide(color: _teal, width: 2),
    );
    final half = (widget.available / 2).round();
    final entered = num.tryParse(amount.text.trim());
    final isFull = entered == widget.available / 100;
    final isHalf = entered == half / 100;
    return _RoommateTheme(
      child: PopScope(
        canPop: !submitting,
        child: Scaffold(
          backgroundColor: _cream,
          appBar: AppBar(
            backgroundColor: _cream,
            foregroundColor: _ink,
            surfaceTintColor: Colors.transparent,
            toolbarHeight: 76,
            leadingWidth: 60,
            leading: const Padding(
              padding: EdgeInsets.only(left: 4, top: 12),
              child: BackButton(),
            ),
            titleSpacing: 0,
            title: const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text('Record contribution', style: _screenTitle),
            ),
          ),
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: Form(
                    key: form,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: _paper,
                            border: Border.all(color: _border),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            children: [
                              SizedBox.square(
                                dimension: 36,
                                child: FittedBox(
                                  child: CategoryBadge(
                                    category: widget.category,
                                    backgroundColor:
                                        widget.category == 'electricity'
                                        ? _gold
                                        : null,
                                    foregroundColor: _ink,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(widget.title, style: _label),
                                    Text(
                                      '${widget.dueLabel} · you still owe ${_peso(widget.owed)}',
                                      style: _caption,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE1F4F7),
                            border: Border.all(color: const Color(0xFF17A5B8)),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.info_outline,
                                size: 20,
                                color: Color(0xFF045965),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  "Billang doesn't move money. Pay ${widget.collector} first (cash or e-wallet), then record it here.",
                                  style: _label.copyWith(
                                    fontSize: 13.5,
                                    height: 19 / 13.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text('How much did you pay?', style: fieldLabel),
                        const SizedBox(height: 6),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: const [
                              BoxShadow(color: _mint, spreadRadius: 4),
                            ],
                          ),
                          child: TextFormField(
                            controller: amount,
                            enabled: !submitting,
                            onChanged: (_) => setState(() {}),
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            style: _amount.copyWith(fontSize: 34),
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: _paper,
                              isDense: true,
                              focusedBorder: amountBorder,
                              enabledBorder: amountBorder,
                              prefixIcon: Padding(
                                padding: const EdgeInsets.only(
                                  left: 20,
                                  right: 8,
                                ),
                                child: Text(
                                  '₱',
                                  style: _amount.copyWith(
                                    fontSize: 28,
                                    color: _muted,
                                  ),
                                ),
                              ),
                              prefixIconConstraints: const BoxConstraints(
                                minWidth: 0,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                            ),
                            validator: (value) {
                              final input = value?.trim() ?? '';
                              if (!RegExp(r'^\d+(\.\d{1,2})?$')
                                  .hasMatch(input)) {
                                return 'Enter an amount with up to 2 decimal places.';
                              }
                              final parsed = num.tryParse(input);
                              if (parsed == null ||
                                  !parsed.isFinite ||
                                  parsed <= 0 ||
                                  parsed > widget.available / 100) {
                                return 'Enter up to ${_peso(widget.available / 100)}.';
                              }
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            _option(
                              'Full balance ${_peso(widget.available / 100)}',
                              isFull,
                              () => amount.text = (widget.available / 100)
                                  .toStringAsFixed(2),
                            ),
                            if (half < widget.available)
                              _option(
                                'Half ${_peso(half / 100)}',
                                isHalf,
                                () => amount.text = (half / 100)
                                    .toStringAsFixed(2),
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text('How did you pay?', style: fieldLabel),
                        const SizedBox(height: 6),
                        LayoutBuilder(
                          builder: (context, bounds) {
                            final columns =
                                bounds.maxWidth < 300 ||
                                    MediaQuery.textScalerOf(context).scale(14) >
                                        17
                                ? 2
                                : 4;
                            return Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final choice in [
                                  'Cash',
                                  'GCash',
                                  'Maya',
                                  'Bank',
                                ])
                                  SizedBox(
                                    width:
                                        (bounds.maxWidth - 8 * (columns - 1)) /
                                        columns,
                                    child: _option(
                                      choice,
                                      choice == method,
                                      () => method = choice,
                                      payment: true,
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                        Text.rich(
                          TextSpan(
                            text: 'Reference number',
                            style: fieldLabel,
                            children: [
                              TextSpan(
                                text: ' (optional)',
                                style: fieldLabel.copyWith(
                                  color: _muted,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: reference,
                          enabled: !submitting,
                          maxLength: 80,
                          style: _label.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w400,
                          ),
                          decoration: InputDecoration(
                            hintText: '9031 482 7716',
                            counterText: '',
                            filled: true,
                            fillColor: _paper,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 15,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(color: _muted),
                            ),
                            focusedBorder: amountBorder,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.schedule, size: 18, color: _muted),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  style: _caption.copyWith(
                                    fontSize: 13.5,
                                    height: 19 / 13.5,
                                    fontWeight: FontWeight.w400,
                                  ),
                                  children: [
                                    const TextSpan(text: 'It stays '),
                                    const TextSpan(
                                      text: 'pending',
                                      style: TextStyle(
                                        color: _ink,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    TextSpan(
                                      text:
                                          ' until ${widget.collector} confirms it. Your balance only goes down after that.',
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 34),
                  child: _PrimaryButton(
                    label: submitting
                        ? 'Submitting…'
                        : 'Submit for confirmation',
                    onPressed: submitting ? null : submit,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _option(
    String text,
    bool selected,
    VoidCallback choose, {
    bool payment = false,
  }) {
    return OutlinedButton(
      onPressed: submitting ? null : () => setState(choose),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: EdgeInsets.symmetric(horizontal: payment ? 4 : 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(payment ? 14 : 24),
        ),
        side: BorderSide(
          color: selected ? _ink : _muted,
          width: selected ? 2 : 1,
        ),
        backgroundColor: selected ? (payment ? _teal : _goldSoft) : _paper,
        foregroundColor: selected && payment ? Colors.white : _ink,
        textStyle: _label.copyWith(
          fontWeight: selected
              ? (payment ? FontWeight.w800 : FontWeight.w700)
              : FontWeight.w600,
        ),
      ),
      child: Text(text),
    );
  }
}

String _peso(num value) {
  final parts = value.toStringAsFixed(value % 1 == 0 ? 0 : 2).split('.');
  final grouped = parts.first.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '₱$grouped${parts.length == 2 ? '.${parts.last}' : ''}';
}

const _cream = Color(0xFFFBF5E9);
const _paper = Color(0xFFFFFDF8);
const _ink = Color(0xFF2B1A17);
const _teal = Color(0xFF117A72);
const _mint = Color(0xFFDCEFEA);
const _gold = Color(0xFFF5B71F);
const _goldSoft = Color(0xFFFDEFC4);
const _track = Color(0xFFF6E7C9);
const _coral = Color(0xFFF26B5B);

const _border = Color(0xFFE9DCC3);
const _muted = Color(0xFF6B5650);
const _deep = Color(0xFF0B5550);
const _brown = Color(0xFF774900);
const _screenTitle = TextStyle(
  fontFamily: 'Baloo 2',
  color: _ink,
  fontSize: 24,
  height: 1.12,
  fontWeight: FontWeight.w800,
);
const _heading = TextStyle(
  fontFamily: 'Inter',
  color: _ink,
  fontSize: 16,
  height: 1.3,
  fontWeight: FontWeight.w800,
);
const _amount = TextStyle(
  fontFamily: 'Inter',
  color: _ink,
  fontSize: 32,
  height: 1.15,
  letterSpacing: -0.4,
  fontWeight: FontWeight.w800,
);
const _label = TextStyle(
  fontFamily: 'Inter',
  color: _ink,
  fontSize: 14,
  height: 1.35,
  fontWeight: FontWeight.w700,
);
const _caption = TextStyle(
  fontFamily: 'Inter',
  color: _muted,
  fontSize: 12,
  height: 1.35,
  fontWeight: FontWeight.w500,
);

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({required this.label, required this.onPressed});
  final String label;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      boxShadow: onPressed == null
          ? null
          : const [BoxShadow(color: _ink, offset: Offset(0, 3))],
    ),
    child: FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 60),
        backgroundColor: _teal,
        foregroundColor: Colors.white,
        textStyle: _heading.copyWith(color: Colors.white),
        side: const BorderSide(width: 2, color: _ink),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      onPressed: onPressed,
      child: Text(label),
    ),
  );
}

class _BillSummary extends StatelessWidget {
  const _BillSummary({
    required this.total,
    required this.collected,
    required this.remaining,
    required this.count,
    required this.due,
    required this.paid,
  });
  final num total, collected, remaining;
  final int count;
  final String due;
  final bool paid;

  @override
  Widget build(BuildContext context) {
    final small = _caption.copyWith(fontWeight: FontWeight.w700, color: _brown);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
      decoration: BoxDecoration(
        color: _paper,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            runSpacing: 6,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Total bill · split $count ways',
                    style: _caption.copyWith(fontWeight: FontWeight.w600),
                  ),
                  Text(_peso(total), style: _amount),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: _goldSoft,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.calendar_today_outlined,
                      size: 12,
                      color: _brown,
                    ),
                    const SizedBox(width: 6),
                    Text(due, style: small),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: total == 0 ? 0 : (collected / total).clamp(0, 1).toDouble(),
            minHeight: 12,
            borderRadius: BorderRadius.circular(10),
            color: _teal,
            backgroundColor: _track,
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                '${_peso(collected)} collected',
                style: _label.copyWith(fontSize: 13, color: _deep),
              ),
              Text(
                '${_peso(remaining)} remaining',
                style: _label.copyWith(fontSize: 13, color: _muted),
              ),
            ],
          ),
          const Divider(height: 24, thickness: 1.5, color: _border),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: _goldSoft,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  remaining > 0 ? '1 · Collecting' : '1 · Collected',
                  style: small,
                ),
              ),
              CustomPaint(
                painter: const _DashedOutline(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Text(
                    paid ? '2 · Landlord paid' : '2 · Landlord not paid yet',
                    style: small.copyWith(color: _muted),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DashedOutline extends CustomPainter {
  const _DashedOutline();
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(size.height / 2),
        ),
      );
    final paint = Paint()
      ..color = _muted
      ..style = PaintingStyle.stroke;
    final metric = path.computeMetrics().first;
    for (double offset = 0; offset < metric.length; offset += 5) {
      canvas.drawPath(metric.extractPath(offset, offset + 3), paint);
    }
  }

  @override
  bool shouldRepaint(_DashedOutline oldDelegate) => false;
}
