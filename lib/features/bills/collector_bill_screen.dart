import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/app_helpers.dart';
import '../../core/widgets/billang_bottom_nav.dart';
import '../../core/widgets/billang_widgets.dart';
import 'pay_landlord_screen.dart';
import '../reminders/reminder_notifications.dart';

typedef _Row = Map<String, dynamic>;

class CollectorBillScreen extends StatefulWidget {
  const CollectorBillScreen({
    required this.client,
    required this.bill,
    required this.room,
    required this.onSelectTab,
    this.dueLabel,
    super.key,
  });

  final SupabaseClient client;
  final Map<String, dynamic> bill;
  final Map<String, dynamic> room;
  final ValueChanged<int> onSelectTab;
  final String? dueLabel;

  @override
  State<CollectorBillScreen> createState() => _CollectorBillScreenState();
}

class _CollectorBillScreenState extends State<CollectorBillScreen> {
  late Future<_CollectorBillData> _details = _load();
  late final Timer _timer;

  bool _refreshing = false;
  bool _mutated = false;
  final Set<String> _processingIds = <String>{};

  static const _confirmedAvatarColors = [
    BillangColors.gold,
    BillangColors.paper,
    Color(0xFFF26B5B),
    BillangColors.cyan,
    BillangColors.mint,
  ];

  String get _billId => widget.bill['id'] as String;
  String? get _userId => widget.client.auth.currentUser?.id;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (ModalRoute.of(context)?.isCurrent == true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _poll();
      }
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  Future<_CollectorBillData> _load() async {
    final results = await Future.wait<dynamic>([
      widget.client
          .from('bills')
          .select(
            'id,room_id,title,category,total_amount,due_date,created_at,paid_to_landlord_at,'
            'bill_shares(user_id,share_amount,confirmed_amount),'
            'bill_payments(id,user_id,amount,status,created_at,confirmed_at,'
            'bill_payment_details(method,reference_number))',
          )
          .eq('id', _billId)
          .single(),
      widget.client.rpc<dynamic>(
        'billang_roster',
        params: {'target_room': widget.room['id'] ?? widget.room['room_id']},
      ),
    ]);

    final bill = Map<String, dynamic>.from(results[0] as Map);
    final roster = (results[1] as Iterable<dynamic>)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    final shares = (bill['bill_shares'] as List<dynamic>)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final payments = (bill['bill_payments'] as List<dynamic>)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    return _CollectorBillData(
      bill: bill,
      roster: roster,
      shares: shares,
      payments: payments,
    );
  }

  Future<void> _poll() async {
    if (_refreshing || _processingIds.isNotEmpty) return;
    _refreshing = true;
    final previous = _details;
    try {
      final before = await previous;
      final after = await _load();
      if (!mounted || previous != _details) return;

      final beforePendingIds = before.pendingPayments
          .map((p) => p['id'] as String)
          .toSet();
      final newSubmissions = after.pendingPayments
          .where((p) => !beforePendingIds.contains(p['id']))
          .toList();

      setState(() => _details = Future.value(after));

      if (newSubmissions.isNotEmpty &&
          ModalRoute.of(context)?.isCurrent == true) {
        final latest = newSubmissions.last;
        final sender = after.firstNameFor(latest['user_id'] as String);
        final amount = _peso(latest['amount'] as num);
        showBillangNotice(
          context,
          '$sender recorded $amount for ${after.bill['title']}.',
        );
      }
    } catch (_) {
      // Keep last successful snapshot on temporary network error.
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _confirmPayment(_Row payment, String firstName) async {
    final paymentId = payment['id'] as String;
    if (_processingIds.contains(paymentId)) return;

    setState(() => _processingIds.add(paymentId));
    try {
      await widget.client.rpc<void>(
        'confirm_bill_payment',
        params: {'target_payment': paymentId},
      );
      refreshBillieReminders();
      _mutated = true;
      if (!mounted) return;
      setState(() => _details = _load());
      showBillangNotice(
        context,
        'Confirmed ${_peso(payment['amount'] as num)} from $firstName.',
      );
    } on PostgrestException catch (e) {
      if (mounted) showBillangNotice(context, e.message);
    } catch (_) {
      if (mounted) {
        showBillangNotice(context, 'Could not confirm payment. Try again.');
      }
    } finally {
      if (mounted) setState(() => _processingIds.remove(paymentId));
    }
  }

  Future<void> _rejectPayment(_Row payment, String firstName) async {
    final paymentId = payment['id'] as String;
    if (_processingIds.contains(paymentId)) return;

    final amountLabel = _peso(payment['amount'] as num);
    final formKey = GlobalKey<FormState>();
    var draft = '';
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        backgroundColor: BillangColors.paper,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: BillangColors.ink, width: 2),
        ),
        title: Text(
          'Reject $amountLabel from $firstName?',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            color: BillangColors.ink,
          ),
        ),
        content: Form(
          key: formKey,
          child: TextFormField(
            decoration: const InputDecoration(
              labelText: 'Reason (required)',
              alignLabelWithHint: true,
            ),
            keyboardType: TextInputType.multiline,
            minLines: 3,
            maxLines: 5,
            maxLength: 200,
            onChanged: (value) => draft = value.trim(),
            validator: (value) => (value ?? '').trim().isEmpty
                ? 'Enter a reason for rejecting this contribution.'
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text(
              'Cancel',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: BillangColors.muted,
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, draft);
              }
            },
            child: const Text(
              'Reject',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: Color(0xFFC63D2F),
              ),
            ),
          ),
        ],
      ),
    );

    if (reason == null || !mounted || _processingIds.contains(paymentId)) {
      return;
    }

    setState(() => _processingIds.add(paymentId));
    String? failure;
    try {
      // The SQL function returns void. Ignore its response body.
      await widget.client.rpc(
        'reject_bill_payment',
        params: {'target_payment': paymentId, 'reason': reason},
      );
    } catch (error) {
      failure = error is PostgrestException
          ? error.message
          : 'Could not verify the rejection. Refresh the bill before retrying.';
      try {
        // A response error can occur after the database commits the update.
        final saved = await widget.client
            .from('bill_payments')
            .select('status')
            .eq('id', paymentId)
            .maybeSingle();
        if (saved?['status'] == 'rejected') failure = null;
      } catch (_) {
        // Keep the failure message when the current status cannot be read.
      }
    }

    if (!mounted) return;
    if (failure == null) {
      _mutated = true;
      refreshBillieReminders();
    }
    setState(() {
      _processingIds.remove(paymentId);
      _details = _load();
    });
    showBillangNotice(
      context,
      failure ?? 'Rejected $amountLabel entry from $firstName.',
    );
  }

  Future<void> _openRecordOwnShareSheet(
    Map<String, dynamic> bill,
    num remainingShare,
  ) async {
    final recorded = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: BillangColors.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _RecordCollectorShareSheet(
        client: widget.client,
        billId: _billId,
        billTitle: (bill['title'] as String?) ?? 'Bill',
        maxAmount: remainingShare,
      ),
    );

    if (recorded == true && mounted) {
      _mutated = true;
      setState(() => _details = _load());
      showBillangNotice(context, 'Your share has been confirmed.');
    }
  }

  Future<void> _openPayLandlord(_CollectorBillData data) async {
    final paid = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PayLandlordScreen(
          client: widget.client,
          bill: data.bill,
          room: widget.room,
          confirmedTotal: data.confirmedTotal,
          confirmedMemberCount: data.sortedConfirmedShares(_userId).length,
          totalMemberCount: data.shares.length,
          subtitle: _formatHeaderSubtitle(data.bill),
        ),
      ),
    );
    if (paid == true && mounted) {
      _mutated = true;
      Navigator.pop(context, true);
    }
  }

  String _peso(num value) {
    final parts = value.toStringAsFixed(value % 1 == 0 ? 0 : 2).split('.');
    final whole = parts.first.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return '₱$whole${parts.length == 2 ? '.${parts.last}' : ''}';
  }

  String _formatHeaderSubtitle(Map<String, dynamic> bill) {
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
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    final created = DateTime.tryParse(bill['created_at'] as String? ?? '')
        ?.toLocal();
    final due = DateTime.tryParse(bill['due_date'] as String? ?? '')?.toLocal();

    if (widget.dueLabel != null && widget.dueLabel!.trim().isNotEmpty) {
      if (created != null && due != null) {
        return '${months[created.month - 1]} ${created.day} – '
            '${months[due.month - 1]} ${due.day} · ${widget.dueLabel}';
      }
      return widget.dueLabel!;
    }

    if (created != null && due != null) {
      return '${months[created.month - 1]} ${created.day} – '
          '${months[due.month - 1]} ${due.day} · '
          'due ${weekdays[due.weekday - 1]}, ${months[due.month - 1]} ${due.day}';
    }
    if (due != null) {
      return 'due ${weekdays[due.weekday - 1]}, ${months[due.month - 1]} ${due.day}';
    }
    return 'Actual bill';
  }

  String _formatMethod(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'gcash':
        return 'GCash';
      case 'maya':
        return 'Maya';
      case 'bank':
        return 'Bank';
      case 'cash':
        return 'Cash';
      default:
        return 'GCash';
    }
  }

  String _formatTimestamp(String? iso) {
    final dt = iso == null ? null : DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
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
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '${months[dt.month - 1]} ${dt.day}, $hour12:$minute $period';
  }

  String _initialsFor(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.substring(0, name.length >= 2 ? 2 : 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final fallbackTitle = widget.bill['title'] as String? ?? 'Bill';
    final fallbackCategory = widget.bill['category'] as String? ?? 'other';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _mutated);
      },
      child: Scaffold(
        backgroundColor: BillangColors.cream,
        appBar: AppBar(
          backgroundColor: BillangColors.cream,
          foregroundColor: BillangColors.ink,
          surfaceTintColor: Colors.transparent,
          toolbarHeight: 76,
          leadingWidth: 56,
          leading: Padding(
            padding: const EdgeInsets.only(left: 8, top: 10),
            child: IconButton(
              onPressed: () => Navigator.pop(context, _mutated),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
          ),
          titleSpacing: 0,
          title: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fallbackTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    color: BillangColors.ink,
                    height: 1.1,
                  ),
                ),
                Text(
                  _formatHeaderSubtitle(widget.bill),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: BillangColors.muted,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 20, top: 10),
              child: CategoryBadge(
                category: fallbackCategory,
                backgroundColor: fallbackCategory == 'wifi'
                    ? BillangColors.cyan
                    : null,
              ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: BillangBottomNav(
            currentIndex: 1,
            onSelect: (tab) {
              Navigator.pop(context, _mutated);
              widget.onSelectTab(tab);
            },
          ),
        ),
        body: FutureBuilder<_CollectorBillData>(
          future: _details,
          builder: (context, snapshot) {
            if (!snapshot.hasData &&
                snapshot.connectionState != ConnectionState.done) {
              return const Center(
                child: CircularProgressIndicator(color: BillangColors.teal),
              );
            }

            final data = snapshot.data;
            if (data == null) {
              return Center(
                child: TextButton(
                  onPressed: () => setState(() => _details = _load()),
                  child: const Text(
                    'Could not load bill details. Tap to retry',
                  ),
                ),
              );
            }

            final total = (data.bill['total_amount'] as num?) ?? 0;
            final confirmedTotal = data.confirmedTotal;
            final remainingTotal =
                (((total - confirmedTotal) * 100).round() / 100).clamp(
                  0,
                  total,
                );
            final pendingTotal = data.pendingTotal;
            final isPaidToLandlord = data.bill['paid_to_landlord_at'] != null;
            final toReview = data.pendingPayments;
            final confirmedShares = data.sortedConfirmedShares(_userId);

            final myShareRow = _userId == null ? null : data.shareFor(_userId!);
            final myShareAmount = (myShareRow?['share_amount'] as num?) ?? 0;
            final myConfirmedAmount =
                (myShareRow?['confirmed_amount'] as num?) ?? 0;
            final myRemainingShare = (myShareAmount - myConfirmedAmount).clamp(
              0,
              myShareAmount,
            );

            return RefreshIndicator(
              color: BillangColors.teal,
              onRefresh: () async {
                final fresh = _load();
                setState(() => _details = fresh);
                await fresh;
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                children: [
                  // 1. Collection Progress Card
                  BillangCard(
                    color: BillangColors.paper,
                    borderRadius: 22,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Confirmed of ${_peso(total)}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: BillangColors.muted,
                              ),
                            ),
                            StatusPill(
                              label: isPaidToLandlord
                                  ? 'Paid to landlord'
                                  : remainingTotal == 0
                                  ? 'Collected'
                                  : 'Collecting',
                              backgroundColor: isPaidToLandlord
                                  ? BillangColors.teal
                                  : BillangColors.goldSoft,
                              foregroundColor: isPaidToLandlord
                                  ? Colors.white
                                  : const Color(0xFF774900),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _peso(confirmedTotal),
                          style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5,
                            color: BillangColors.ink,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 12),
                        LinearProgressIndicator(
                          value: total == 0
                              ? 0
                              : (confirmedTotal / total).clamp(0, 1).toDouble(),
                          minHeight: 12,
                          borderRadius: BorderRadius.circular(10),
                          color: BillangColors.teal,
                          backgroundColor: const Color(0xFFF6E7C9),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          runAlignment: WrapAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text(
                              '${_peso(remainingTotal)} remaining',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: BillangColors.muted,
                              ),
                            ),
                            if (pendingTotal > 0)
                              Text(
                                '${_peso(pendingTotal)} pending',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF774900),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // 2. "To review · N" Section
                  if (toReview.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    Text(
                      'To review · ${toReview.length}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: BillangColors.ink,
                      ),
                    ),
                    const SizedBox(height: 10),
                    for (final payment in toReview) ...[
                      _buildReviewCard(data, payment),
                      const SizedBox(height: 12),
                    ],
                  ],

                  // 3. "Confirmed · N" Section
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Confirmed · ${confirmedShares.length}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: BillangColors.ink,
                        ),
                      ),
                      if (!isPaidToLandlord && myRemainingShare > 0)
                        TextButton(
                          onPressed: () => _openRecordOwnShareSheet(
                            data.bill,
                            myRemainingShare,
                          ),
                          style: TextButton.styleFrom(
                            foregroundColor: BillangColors.teal,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            textStyle: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          child: Text(
                            'Record my share (${_peso(myRemainingShare)})',
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (confirmedShares.isEmpty)
                    BillangCard(
                      padding: const EdgeInsets.all(14),
                      child: const Text(
                        'No confirmed payments yet.',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: BillangColors.muted,
                        ),
                      ),
                    )
                  else
                    for (var i = 0; i < confirmedShares.length; i++) ...[
                      _buildConfirmedRow(
                        data: data,
                        share: confirmedShares[i],
                        avatarColor:
                            _confirmedAvatarColors[i %
                                _confirmedAvatarColors.length],
                      ),
                      const SizedBox(height: 8),
                    ],

                  // 4. Audit Trail Note
                  const SizedBox(height: 12),
                  const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.schedule,
                        size: 18,
                        color: BillangColors.muted,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Corrections are saved in the audit trail, so nothing disappears.',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.35,
                            fontWeight: FontWeight.w500,
                            color: BillangColors.muted,
                          ),
                        ),
                      ),
                    ],
                  ),

                  // 5. Pay Landlord CTA
                  if (!isPaidToLandlord) ...[
                    const SizedBox(height: 22),
                    BillangButton(
                      label: remainingTotal == 0
                          ? 'Pay landlord (${_peso(total)})'
                          : 'Waiting for full collection',
                      onPressed: remainingTotal == 0
                          ? () => _openPayLandlord(data)
                          : null,
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildReviewCard(_CollectorBillData data, _Row payment) {
    final paymentId = payment['id'] as String;
    final payerId = payment['user_id'] as String;
    final amount = (payment['amount'] as num?) ?? 0;
    final firstName = data.firstNameFor(payerId);
    final initials = _initialsFor(data.fullNameFor(payerId));
    final busy = _processingIds.contains(paymentId);

    final rawDetail = payment['bill_payment_details'];
    final detailMap = rawDetail is List && rawDetail.isNotEmpty
        ? Map<String, dynamic>.from(rawDetail.first as Map)
        : rawDetail is Map
        ? Map<String, dynamic>.from(rawDetail)
        : null;

    final method = _formatMethod(detailMap?['method'] as String?);
    final ref = (detailMap?['reference_number'] as String? ?? '').trim();
    final timeStr = _formatTimestamp(payment['created_at'] as String?);

    final metaParts = <String>[
      method,
      if (ref.isNotEmpty) 'Ref. $ref',
      if (timeStr.isNotEmpty) timeStr,
    ];

    final shareRow = data.shareFor(payerId);
    final totalShare = (shareRow?['share_amount'] as num?) ?? 0;
    final alreadyConfirmed = (shareRow?['confirmed_amount'] as num?) ?? 0;
    final currentBalance = (totalShare - alreadyConfirmed).clamp(0, totalShare);
    final nextBalance = (currentBalance - amount).clamp(0, totalShare);

    return BillangCard(
      color: BillangColors.paper,
      boldBorder: true,
      borderRadius: 20,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: BillangColors.mint,
                  shape: BoxShape.circle,
                  border: Border.all(color: BillangColors.ink, width: 1.8),
                ),
                child: Text(
                  initials,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: BillangColors.ink,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      firstName,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: BillangColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      metaParts.join(' · '),
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        fontWeight: FontWeight.w500,
                        color: BillangColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _peso(amount),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: BillangColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            "Check your $method, then confirm.$firstName's balance goes from "
            '${_peso(currentBalance)} to${_peso(nextBalance)}.',
            style: const TextStyle(
              fontSize: 13,
              height: 1.4,
              fontWeight: FontWeight.w500,
              color: BillangColors.muted,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                flex: 4,
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    onPressed: busy
                        ? null
                        : () => _rejectPayment(payment, firstName),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: const Color(0xFFFBE9E7),
                      foregroundColor: const Color(0xFFC63D2F),
                      side: const BorderSide(
                        color: Color(0xFFD96B5F),
                        width: 1.8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    child: const Text('Reject'),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 6,
                child: BillangButton(
                  label: busy ? 'Working…' : 'Confirm ${_peso(amount)}',
                  height: 48,
                  fontSize: 15,
                  onPressed: busy
                      ? null
                      : () => _confirmPayment(payment, firstName),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildConfirmedRow({
    required _CollectorBillData data,
    required _Row share,
    required Color avatarColor,
  }) {
    final memberId = share['user_id'] as String;
    final isSelf = memberId == _userId;
    final firstName = data.firstNameFor(memberId);
    final initials = _initialsFor(data.fullNameFor(memberId));
    final confirmedAmount = (share['confirmed_amount'] as num?) ?? 0;

    return BillangCard(
      color: BillangColors.paper,
      borderRadius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: avatarColor,
              shape: BoxShape.circle,
              border: Border.all(color: BillangColors.ink, width: 1.8),
            ),
            child: Text(
              initials,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                color: BillangColors.ink,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: BillangColors.ink,
                ),
                children: [
                  TextSpan(text: firstName),
                  if (isSelf)
                    const TextSpan(
                      text: ' · you',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: BillangColors.muted,
                      ),
                    ),
                ],
              ),
            ),
          ),
          Text(
            _peso(confirmedAmount),
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: BillangColors.ink,
            ),
          ),
          const SizedBox(width: 10),
          const CircleAvatar(
            radius: 12,
            backgroundColor: BillangColors.mint,
            child: Icon(
              Icons.check_rounded,
              size: 14,
              color: BillangColors.teal,
            ),
          ),
        ],
      ),
    );
  }
}

class _CollectorBillData {
  _CollectorBillData({
    required this.bill,
    required this.roster,
    required this.shares,
    required this.payments,
  });

  final _Row bill;
  final List<_Row> roster;
  final List<_Row> shares;
  final List<_Row> payments;

  num get confirmedTotal => shares.fold<num>(
    0,
    (sum, s) => sum + ((s['confirmed_amount'] as num?) ?? 0),
  );

  num get pendingTotal => pendingPayments.fold<num>(
    0,
    (sum, p) => sum + ((p['amount'] as num?) ?? 0),
  );

  List<_Row> get pendingPayments {
    final list = payments.where((p) => p['status'] == 'pending').toList()
      ..sort((a, b) {
        final aDt =
            DateTime.tryParse(a['created_at'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0);
        final bDt =
            DateTime.tryParse(b['created_at'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0);
        return aDt.compareTo(bDt);
      });
    return list;
  }

  List<_Row> sortedConfirmedShares(String? selfId) {
    final order = roster.map((r) => r['member_id']).toList();
    return shares
        .where((s) => ((s['confirmed_amount'] as num?) ?? 0) > 0)
        .toList()
      ..sort((a, b) {
        if (a['user_id'] == selfId) return -1;
        if (b['user_id'] == selfId) return 1;
        return order
            .indexOf(a['user_id'])
            .compareTo(order.indexOf(b['user_id']));
      });
  }

  _Row? shareFor(String userId) =>
      shares.where((s) => s['user_id'] == userId).firstOrNull;

  String fullNameFor(String userId) {
    final member = roster.where((m) => m['member_id'] == userId).firstOrNull;
    return (member?['display_name'] as String?) ?? 'Roommate';
  }

  String firstNameFor(String userId) =>
      fullNameFor(userId).split(RegExp(r'\s+')).first;
}

class _RecordCollectorShareSheet extends StatefulWidget {
  const _RecordCollectorShareSheet({
    required this.client,
    required this.billId,
    required this.billTitle,
    required this.maxAmount,
  });

  final SupabaseClient client;
  final String billId;
  final String billTitle;
  final num maxAmount;

  @override
  State<_RecordCollectorShareSheet> createState() =>
      _RecordCollectorShareSheetState();
}

class _RecordCollectorShareSheetState
    extends State<_RecordCollectorShareSheet> {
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
        params: {'target_bill': widget.billId, 'pay_amount': amount},
      );
      refreshBillieReminders();
      if (mounted) Navigator.of(context).pop(true);
    } on PostgrestException catch (e) {
      if (mounted) showBillangNotice(context, e.message);
    } catch (_) {
      if (mounted) showBillangNotice(context, 'Could not record your share.');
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
            'Record my share · ${widget.billTitle}',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: BillangColors.ink,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'As collector, your contribution is confirmed immediately.',
            style: TextStyle(fontSize: 13, color: BillangColors.muted),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: BillangColors.ink,
            ),
            decoration: InputDecoration(
              labelText: 'Amount to pay (max ${formatPeso(widget.maxAmount)})',
              filled: true,
              fillColor: BillangColors.paper,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: BillangColors.borderSoft,
                  width: 1.5,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: BillangColors.teal,
                  width: 2,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          BillangButton(
            label: _saving ? 'Saving…' : 'Confirm my share',
            onPressed: _saving ? null : _submit,
          ),
        ],
      ),
    );
  }
}
