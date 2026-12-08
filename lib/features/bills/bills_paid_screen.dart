import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/billang_bottom_nav.dart';
import '../../core/widgets/billang_widgets.dart';
import '../../core/widgets/billie_artwork.dart';

typedef _Row = Map<String, dynamic>;

class BillsPaidScreen extends StatefulWidget {
  const BillsPaidScreen({
    required this.client,
    required this.bill,
    required this.room,
    required this.onSelectTab,
    super.key,
  });

  final SupabaseClient client;
  final Map<String, dynamic> bill;
  final Map<String, dynamic> room;
  final ValueChanged<int> onSelectTab;

  @override
  State<BillsPaidScreen> createState() => _BillsPaidScreenState();
}

class _BillsPaidScreenState extends State<BillsPaidScreen> {
  late Future<_Row> _details = _load();

  String get _billId => widget.bill['id'] as String;
  String? get _userId => widget.client.auth.currentUser?.id;

  Future<_Row> _load() async {
    final billData = await widget.client
        .from('bills')
        .select(
          'id,title,category,total_amount,created_at,paid_to_landlord_at,'
          'landlord_paid_amount,landlord_reference_number,'
          'landlord_payment_method,receipt_storage_path,'
          'bill_shares(user_id,share_amount,confirmed_amount),'
          'bill_payments(id,user_id,status,amount,confirmed_at,bill_payment_details(method,reference_number))',
        )
        .eq('id', _billId)
        .single();

    final dynamic rawRoster = await widget.client.rpc<dynamic>(
      'billang_roster',
      params: {'target_room': widget.room['id'] ?? widget.room['room_id']},
    );

    final billMap = Map<String, dynamic>.from(billData);
    String? signedReceiptUrl;
    final receiptPath =
        (billMap['receipt_storage_path'] as String? ?? '').trim();
    if (receiptPath.isNotEmpty) {
      try {
        signedReceiptUrl = await widget.client.storage
            .from('bill-receipts')
            .createSignedUrl(receiptPath, 3600);
      } catch (_) {
        // Fallback to placeholder card if signed URL fails
      }
    }

    return {
      'bill': billMap,
      'roster': (rawRoster as List<dynamic>)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
      'signedReceiptUrl': signedReceiptUrl,
    };
  }

  String _peso(num value) {
    final parts = value.toStringAsFixed(value % 1 == 0 ? 0 : 2).split('.');
    final whole = parts.first.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return '₱$whole${parts.length == 2 ? '.${parts.last}' : ''}';
  }

  String _shortDate(String? iso) {
    final dt = iso == null ? null : DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return 'recently';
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
    return '${months[dt.month - 1]} ${dt.day}';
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

  void _openReceiptModal({
    required String title,
    required num total,
    required num landlordPaidAmount,
    required num myShare,
    required String collectorName,
    required String paidDate,
    required String landlordMethod,
    required String landlordReference,
    required String? signedReceiptUrl,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: BillangColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      '$title receipt',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: BillangColors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const StatusPill(
                    label: 'Paid to landlord',
                    backgroundColor: BillangColors.teal,
                    foregroundColor: Colors.white,
                    icon: Icons.check_rounded,
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Landlord receipt image preview
              if (signedReceiptUrl != null && signedReceiptUrl.isNotEmpty) ...[
                Container(
                  constraints: const BoxConstraints(maxHeight: 280),
                  decoration: BoxDecoration(
                    color: BillangColors.cream,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: BillangColors.ink, width: 2),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InteractiveViewer(
                    minScale: 1,
                    maxScale: 4,
                    child: Image.network(
                      signedReceiptUrl,
                      fit: BoxFit.contain,
                      width: double.infinity,
                      loadingBuilder: (context, child, progress) {
                        if (progress == null) return child;
                        return const SizedBox(
                          height: 180,
                          child: Center(
                            child: CircularProgressIndicator(
                              color: BillangColors.teal,
                            ),
                          ),
                        );
                      },
                      errorBuilder: (_, _, _) => const Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                          'Could not load receipt image.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: BillangColors.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],

              BillangCard(
                color: BillangColors.cream,
                boldBorder: true,
                child: Column(
                  children: [
                    _receiptRow('Paid to landlord', _peso(landlordPaidAmount)),
                    const Divider(height: 20, color: BillangColors.borderSoft),
                    _receiptRow(
                      'Settled by',
                      '$collectorName via $landlordMethod',
                    ),
                    if (landlordReference.isNotEmpty) ...[
                      const Divider(height: 20, color: BillangColors.borderSoft),
                      _receiptRow('Reference no.', landlordReference),
                    ],
                    const Divider(height: 20, color: BillangColors.borderSoft),
                    _receiptRow('Date paid', paidDate),
                    const Divider(height: 20, color: BillangColors.borderSoft),
                    _receiptRow('Room total bill', _peso(total)),
                    const Divider(height: 20, color: BillangColors.borderSoft),
                    _receiptRow('Your confirmed share', _peso(myShare)),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              BillangButton(
                label: 'Done',
                onPressed: () => Navigator.pop(sheetContext),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _receiptRow(String label, String value) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(
        label,
        style: const TextStyle(fontSize: 13, color: BillangColors.muted),
      ),
      const SizedBox(width: 12),
      Flexible(
        child: Text(
          value,
          textAlign: TextAlign.end,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: BillangColors.ink,
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final fallbackTitle = widget.bill['title'] as String? ?? 'Bill';

    return Scaffold(
      backgroundColor: BillangColors.cream,
      appBar: AppBar(
        backgroundColor: BillangColors.cream,
        foregroundColor: BillangColors.ink,
        surfaceTintColor: Colors.transparent,
        toolbarHeight: 76,
        leadingWidth: 56,
        leading: const Padding(
          padding: EdgeInsets.only(left: 8, top: 10),
          child: BackButton(),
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
              const Text(
                'Actual bill',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: BillangColors.muted,
                ),
              ),
            ],
          ),
        ),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 20, top: 10),
            child: StatusPill(
              label: 'Paid to landlord',
              backgroundColor: BillangColors.teal,
              foregroundColor: Colors.white,
              icon: Icons.check_rounded,
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: BillangBottomNav(
          currentIndex: 1,
          onSelect: (tab) {
            Navigator.pop(context);
            widget.onSelectTab(tab);
          },
        ),
      ),
      body: FutureBuilder<_Row>(
        future: _details,
        builder: (context, snapshot) {
          if (!snapshot.hasData &&
              snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: CircularProgressIndicator(color: BillangColors.teal),
            );
          }
          if (!snapshot.hasData) {
            return Center(
              child: TextButton(
                onPressed: () => setState(() => _details = _load()),
                child: const Text('Could not load receipt. Tap to retry'),
              ),
            );
          }

          final bill = snapshot.data!['bill'] as _Row;
          final roster = snapshot.data!['roster'] as List<dynamic>;
          final signedReceiptUrl =
              snapshot.data!['signedReceiptUrl'] as String?;

          final shares = (bill['bill_shares'] as List<dynamic>)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          final payments = (bill['bill_payments'] as List<dynamic>)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();

          final collectorId = widget.room['collector_id'];
          final collectorRow = roster
              .cast<_Row>()
              .where((m) => m['member_id'] == collectorId)
              .firstOrNull;
          final collectorName =
              (collectorRow?['display_name'] as String?)
                  ?.split(RegExp(r'\s+'))
                  .first ??
              'Collector';

          final myShareRow = shares
              .where((s) => s['user_id'] == _userId)
              .firstOrNull;
          final total = (bill['total_amount'] as num?) ?? 0;
          final landlordPaidAmount =
              (bill['landlord_paid_amount'] as num?) ?? total;
          final myShare = (myShareRow?['share_amount'] as num?) ?? 0;
          final myConfirmed = (myShareRow?['confirmed_amount'] as num?) ?? 0;
          final isMyShareConfirmed = myConfirmed >= myShare;

          final landlordMethod = _formatMethod(
            bill['landlord_payment_method'] as String?,
          );
          final landlordReference =
              (bill['landlord_reference_number'] as String? ?? '').trim();

          final paidDate = _shortDate(bill['paid_to_landlord_at'] as String?);
          final createdDate = _shortDate(bill['created_at'] as String?);

          final confirmedTimestamps = payments
              .where(
                (p) => p['status'] == 'confirmed' && p['confirmed_at'] != null,
              )
              .map((p) => DateTime.tryParse(p['confirmed_at'] as String))
              .whereType<DateTime>()
              .toList()
            ..sort();
          final completeDate = confirmedTimestamps.isNotEmpty
              ? _shortDate(confirmedTimestamps.last.toIso8601String())
              : paidDate;

          final count = shares.length;
          final splitEach = count > 0 ? total / count : myShare;

          final history = [
            (
              title: 'Bill created · $createdDate',
              subtitle:
                  '$collectorName split ${_peso(total)} equally, ${_peso(splitEach)} each',
              done: false,
            ),
            (
              title: 'Collection complete · $completeDate',
              subtitle:
                  '${_peso(total)} confirmed from all $count roommate${count == 1 ? '' : 's'}',
              done: false,
            ),
            (
              title: 'Paid to landlord · $paidDate',
              subtitle: 'Receipt attached by $collectorName',
              done: true,
            ),
          ];

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              // 1. BAYAD NA! Billie Banner
              BillangCard(
                color: BillangColors.mint,
                boldBorder: true,
                raised: true,
                padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const SizedBox(
                      width: 100,
                      height: 124,
                      child: BillieArtwork(
                        pose: BilliePose.wave,
                        transparentBackground: true,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: BillangCard(
                        color: BillangColors.paper,
                        boldBorder: true,
                        borderRadius: 16,
                        padding: const EdgeInsets.all(13),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'BAYAD NA!',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.8,
                                color: BillangColors.teal,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              'Paid to landlord on $paidDate. The receipt is saved below.',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                height: 1.32,
                                color: BillangColors.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // 2. Paid Summary & Receipt Card
              BillangCard(
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Total bill',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: BillangColors.muted,
                            ),
                          ),
                          Text(
                            _peso(total),
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              color: BillangColors.ink,
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Your share',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: BillangColors.muted,
                            ),
                          ),
                          Text(
                            '${_peso(myShare)}${isMyShareConfirmed ? ' · confirmed' : ''}',
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                              color: BillangColors.ink,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Paid by $collectorName via $landlordMethod',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: BillangColors.muted,
                            ),
                          ),
                          if (landlordReference.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Ref. $landlordReference',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: BillangColors.ink,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _openReceiptModal(
                        title: bill['title'] as String? ?? fallbackTitle,
                        total: total,
                        landlordPaidAmount: landlordPaidAmount,
                        myShare: myShare,
                        collectorName: collectorName,
                        paidDate: paidDate,
                        landlordMethod: landlordMethod,
                        landlordReference: landlordReference,
                        signedReceiptUrl: signedReceiptUrl,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Column(
                          children: [
                            Container(
                              width: 88,
                              height: 108,
                              decoration: BoxDecoration(
                                color: BillangColors.paper,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: BillangColors.ink,
                                  width: 1.8,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: BillangColors.ink,
                                    offset: Offset(2, 2),
                                  ),
                                ],
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: signedReceiptUrl != null &&
                                      signedReceiptUrl.isNotEmpty
                                  ? Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        Image.network(
                                          signedReceiptUrl,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) =>
                                              _placeholderReceiptCard(),
                                        ),
                                        Positioned(
                                          right: 6,
                                          bottom: 6,
                                          child: Container(
                                            width: 22,
                                            height: 22,
                                            decoration: BoxDecoration(
                                              color: BillangColors.teal,
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: Colors.white,
                                                width: 1.5,
                                              ),
                                            ),
                                            child: const Icon(
                                              Icons.check_rounded,
                                              size: 13,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ],
                                    )
                                  : _placeholderReceiptCard(),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'View receipt',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: BillangColors.teal,
                                decoration: TextDecoration.underline,
                                decorationColor: BillangColors.teal,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              // 3. Bill History Timeline
              const Text(
                'Bill history',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: BillangColors.ink,
                ),
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < history.length; i++)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Column(
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              color: BillangColors.teal,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: BillangColors.ink,
                                width: 1.8,
                              ),
                            ),
                            child: history[i].done
                                ? const Icon(
                                    Icons.check_rounded,
                                    size: 13,
                                    color: Colors.white,
                                  )
                                : null,
                          ),
                          if (i < history.length - 1)
                            Expanded(
                              child: Container(
                                width: 2,
                                color: BillangColors.teal,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            bottom: i < history.length - 1 ? 16 : 0,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                history[i].title,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: BillangColors.ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                history[i].subtitle,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: BillangColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _placeholderReceiptCard() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: const BoxDecoration(
            color: BillangColors.teal,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.check_rounded,
            size: 17,
            color: Colors.white,
          ),
        ),
        _receiptLine(double.infinity),
        _receiptLine(double.infinity),
        _receiptLine(44),
        _receiptLine(double.infinity),
      ],
    ),
  );

  Widget _receiptLine(double width) => Container(
    width: width,
    height: 4,
    decoration: BoxDecoration(
      color: const Color(0xFFD6C7B2),
      borderRadius: BorderRadius.circular(99),
    ),
  );
}