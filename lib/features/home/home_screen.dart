import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/app_helpers.dart';
import '../../core/widgets/billang_widgets.dart';
import '../../core/widgets/billie_artwork.dart';
import '../bills/new_bill_screen.dart';
import '../bills/roommate_bill_screen.dart';

typedef JsonMap = Map<String, dynamic>;

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    required this.client,
    required this.room,
    required this.onSelectTab,
    this.billsOnly = false,
    super.key,
  });

  final SupabaseClient client;
  final JsonMap room;
  final ValueChanged<int> onSelectTab;
  final bool billsOnly;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _loading = true;
  late final Timer _refreshTimer;
  int _request = 0;
  bool _polling = false;
  String? _error;
  String _roomId = '';

  // Member summary values from DB
  num _totalOwed = 0;
  num _totalPending = 0;

  // Collector summary values from DB
  num _confirmedCollected = 0;
  num _totalCycle = 0;
  num _stillToCollect = 0;
  num _pendingToReview = 0;

  var _bills = <JsonMap>[];

  SupabaseClient get _client => widget.client;
  User? get _user => _client.auth.currentUser;
  bool get _isCollector => widget.room['collector_id'] == _user?.id;

  /// Room ID can arrive under different keys depending on where the map
  /// was built (rooms row, room_members row, or a nested join).
  static String _extractRoomId(JsonMap room) {
    final nested = room['rooms'];
    final direct =
        room['id'] ?? room['room_id'] ?? (nested is Map ? nested['id'] : null);
    return (direct ?? '').toString();
  }

  String get _roomName {
    final nested = widget.room['rooms'];
    final name = widget.room['name'] ?? (nested is Map ? nested['name'] : null);
    final text = (name ?? '').toString().trim();
    return text.isEmpty ? 'Your room' : text;
  }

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
    _roomId = _extractRoomId(widget.room);
    _refreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!_polling &&
          !_loading &&
          ModalRoute.of(context)?.isCurrent == true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _polling = true;
        _fetchSummary(silent: true).whenComplete(() => _polling = false);
      }
    });
    // Remove once you've confirmed which keys the room map carries.
    debugPrint('HomeScreen room map: ${widget.room} -> roomId="$_roomId"');
    _fetchSummary();
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_extractRoomId(oldWidget.room) != _extractRoomId(widget.room)) {
      _roomId = _extractRoomId(widget.room);
      _fetchSummary();
    }
  }

  @override
  void dispose() {
    _refreshTimer.cancel();
    super.dispose();
  }

  Future<void> _fetchSummary({bool silent = false}) async {
    final request = ++_request;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      // Fallback: look up the room from membership if the map had no ID.
      if (_roomId.isEmpty && _user != null) {
        final rows = await _client
            .from('room_members')
            .select('room_id')
            .eq('user_id', _user!.id)
            .limit(1);
        if (rows.isNotEmpty && rows.first['room_id'] != null) {
          _roomId = rows.first['room_id'].toString();
        }
      }

      if (_roomId.isEmpty) {
        throw const FormatException('No room found for this user.');
      }

      final raw = await _client.rpc<dynamic>(
        'billang_home_summary',
        params: {'target_room': _roomId},
      );
      if (!mounted) return;
      final data = JsonMap.from(raw as Map);
      final rawBills = (data['bills'] as Iterable<dynamic>?) ?? <dynamic>[];
      final parsedBills = rawBills
          .map((item) => JsonMap.from(item as Map))
          .toList();

      num confirmedCollected = (data['confirmed_collected'] as num?) ?? 0;
      num totalCycle = (data['total_cycle'] as num?) ?? 0;
      num stillToCollect = (data['still_to_collect'] as num?) ?? 0;
      num pendingToReview = (data['pending_to_review'] as num?) ?? 0;

      try {
        // Schema: bill_shares(share_amount, confirmed_amount),
        //         bill_payments(amount, status) where status = 'pending'
        //         means waiting for collector confirmation.
        final dbBillsRaw = await _client
            .from('bills')
            .select(
              'id, total_amount, paid_to_landlord_at, '
              'bill_shares(share_amount, confirmed_amount), '
              'bill_payments(amount, status)',
            )
            .eq('room_id', _roomId);

        final dbById = <String, JsonMap>{};
        for (final row in (dbBillsRaw as Iterable<dynamic>)) {
          final map = JsonMap.from(row as Map);
          dbById[map['id'].toString()] = map;
        }

        num calcCycle = 0;
        num calcConfirmed = 0;
        num calcPending = 0;

        for (final bill in parsedBills) {
          final id = bill['id']?.toString();
          final dbBill = id != null ? dbById[id] : null;
          final totalAmount =
              (bill['total_amount'] as num?) ??
              (dbBill?['total_amount'] as num?) ??
              0;

          num billCollected = (bill['collected_amount'] as num?) ?? 0;
          num billPending = (bill['room_pending_amount'] as num?) ?? 0;
          int reviewCount = (bill['pending_review_count'] as int?) ?? 0;

          if (dbBill != null) {
            if (dbBill['bill_shares'] is Iterable<dynamic>) {
              num sumConfirmed = 0;
              for (final s in dbBill['bill_shares'] as Iterable<dynamic>) {
                final shareMap = JsonMap.from(s as Map);
                sumConfirmed += (shareMap['confirmed_amount'] as num?) ?? 0;
              }
              if (billCollected == 0) billCollected = sumConfirmed;
            }

            if (dbBill['bill_payments'] is Iterable<dynamic>) {
              num sumPending = 0;
              int countPending = 0;
              for (final p in dbBill['bill_payments'] as Iterable<dynamic>) {
                final payMap = JsonMap.from(p as Map);
                if (payMap['status'] == 'pending') {
                  sumPending += (payMap['amount'] as num?) ?? 0;
                  countPending++;
                }
              }
              if (billPending == 0) billPending = sumPending;
              if (reviewCount == 0) reviewCount = countPending;
            }
          }

          bill['total_amount'] = totalAmount;
          bill['collected_amount'] = billCollected;
          bill['room_pending_amount'] = billPending;
          bill['pending_review_count'] = reviewCount;

          if (bill['paid_to_landlord_at'] == null) {
            calcCycle += totalAmount;
            calcConfirmed += billCollected;
            calcPending += billPending;
          }
        }

        if (totalCycle == 0 && calcCycle > 0) {
          totalCycle = calcCycle;
          confirmedCollected = calcConfirmed;
          pendingToReview = calcPending;
          stillToCollect = (calcCycle - calcConfirmed).clamp(
            0,
            double.infinity,
          );
        }
      } catch (e) {
        // Fall back to RPC values if the direct table query is restricted.
        debugPrint('Direct bills query failed, using RPC values: $e');
      }

      if (!mounted || request != _request) return;
      if (silent &&
          _error == null &&
          ModalRoute.of(context)?.isCurrent == true) {
        for (final bill in parsedBills) {
          final previous = _bills
              .where((old) => old['id'] == bill['id'])
              .firstOrNull;
          if (_isCollector &&
              (bill['pending_review_count'] ?? 0) >
                  (previous?['pending_review_count'] ?? 0)) {
            showBillangNotice(
              context,
              "New contribution for ${bill['title']}. Tap the bill to review.",
            );
            break;
          }
          if (!_isCollector &&
              previous != null &&
              (bill['confirmed_amount'] ?? 0) >
                  (previous['confirmed_amount'] ?? 0)) {
            showBillangNotice(
              context,
              "Your collector confirmed your contribution for ${bill['title']}.",
            );
            break;
          }
        }
      }
      setState(() {
        _error = null;
        _totalOwed = (data['total_owed'] as num?) ?? 0;
        _totalPending = (data['total_pending'] as num?) ?? 0;
        _confirmedCollected = confirmedCollected;
        _totalCycle = totalCycle;
        _stillToCollect = stillToCollect;
        _pendingToReview = pendingToReview;
        _bills = parsedBills;
      });
    } on PostgrestException catch (e) {
      if (mounted && request == _request && !silent) {
        setState(() => _error = e.message);
      }
    } on FormatException catch (e) {
      if (mounted && request == _request && !silent) {
        setState(() => _error = e.message);
      }
    } catch (e) {
      debugPrint('_fetchSummary error: $e');
      if (mounted && request == _request && !silent) {
        setState(() => _error = 'Could not load bills. Pull down to retry.');
      }
    } finally {
      if (mounted && request == _request && !silent) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _openCreateBillScreen() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => NewBillScreen(client: _client, room: widget.room),
      ),
    );
    if (created == true) {
      await _fetchSummary();
    }
  }

  Future<void> _openBill(JsonMap bill) async {
    if (_isCollector) {
      if ((bill['pending_review_count'] ?? 0) > 0) {
        await _reviewContributions(bill);
      } else {
        await _openRecordPaymentSheet(bill);
      }
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => RoommateBillScreen(
          client: _client,
          bill: bill,
          room: widget.room,
          dueLabel: 'Due ${_formatShortDate(bill['due_date'] as String)}',
          onSelectTab: widget.onSelectTab,
        ),
      ),
    );
    if (mounted) await _fetchSummary();
  }

  Future<void> _reviewContributions(JsonMap bill) async {
    try {
      final rows = await _client
          .from('bill_payments')
          .select(
            'id,user_id,amount,bill_payment_details(method,reference_number)',
          )
          .eq('bill_id', bill['id'])
          .eq('status', 'pending')
          .order('created_at');
      final roster = await _client.rpc<List<JsonMap>>(
        'billang_roster',
        params: {'target_room': _roomId},
      );
      if (!mounted) return;
      if (rows.isEmpty) {
        showBillangNotice(
          context,
          'All contributions have already been reviewed.',
        );
        await _fetchSummary();
        return;
      }
      final names = {
        for (final member in roster)
          member['member_id']: member['display_name'],
      };
      final payment = await showModalBottomSheet<JsonMap>(
        context: context,
        backgroundColor: BillangColors.cream,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              Text(
                "${bill['title']} · Pending contributions",
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              const Text('Confirm only after you receive the payment.'),
              for (final row in rows) ...[
                const SizedBox(height: 12),
                ContributionReviewCard(
                  payment: row,
                  name: names[row['user_id']] ?? 'Roommate',
                  onConfirm: () => Navigator.pop(context, row),
                ),
              ],
              if ((bill['left_amount'] ?? 0) > 0)
                TextButton(
                  onPressed: () => Navigator.pop(context, <String, dynamic>{}),
                  child: const Text('Record my own share'),
                ),
            ],
          ),
        ),
      );
      if (!mounted || payment == null) return;
      if (payment.isEmpty) {
        await _openRecordPaymentSheet(bill);
        return;
      }
      await _client.rpc(
        'confirm_bill_payment',
        params: {'target_payment': payment['id']},
      );
      if (!mounted) return;
      showBillangNotice(
        context,
        "Confirmed ${formatPeso(payment['amount'])} from ${names[payment['user_id']] ?? 'your roommate'}.",
      );
      await _fetchSummary();
    } catch (error) {
      if (!mounted) return;
      showBillangNotice(
        context,
        error is PostgrestException
            ? error.message
            : 'Could not verify payment status. Refresh and try again.',
      );
      await _fetchSummary();
    }
  }

  Future<void> _openRecordPaymentSheet(JsonMap bill) async {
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

  String _formatMonthDay(String isoDate) {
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
    final dt = DateTime.parse(isoDate);
    return '${months[dt.month - 1]} ${dt.day}';
  }

  int _daysUntil(String isoDate) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime.parse(isoDate);
    return target.difference(today).inDays;
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: BillangColors.teal,
      onRefresh: _fetchSummary,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        children: [
          if (!widget.billsOnly) ...[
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
                        _isCollector
                            ? '$_roomName · Collector · ${_formatHeaderDate(DateTime.now())}'
                            : '$_roomName · ${_formatHeaderDate(DateTime.now())}',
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
                    color: _isCollector
                        ? BillangColors.gold
                        : BillangColors.mint,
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
            _BillieReminderCard(isCollector: _isCollector),
            const SizedBox(height: 14),
            if (_isCollector)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _SummaryStatCard(
                        backgroundColor: const Color(0xFFDDEFEA),
                        borderColor: const Color(0xFF4F9C92),
                        titleColor: const Color(0xFF0F5E56),
                        title: 'Confirmed collected',
                        value: formatPeso(_confirmedCollected),
                        subtitle: 'of ${formatPeso(_totalCycle)} this cycle',
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _SummaryStatCard(
                        backgroundColor: const Color(0xFFFDEDBF),
                        borderColor: const Color(0xFFF3B72C),
                        titleColor: const Color(0xFF7A5600),
                        title: 'Still to collect',
                        value: formatPeso(_stillToCollect),
                        subtitle: _pendingToReview > 0
                            ? '${formatPeso(_pendingToReview)} pending, not counted'
                            : 'No pending entries',
                      ),
                    ),
                  ],
                ),
              )
            else
              _OwedHeroCard(
                owed: _totalOwed,
                pending: _totalPending,
                billCount: _bills.length,
              ),
            const SizedBox(height: 22),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Bills',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.3,
                ),
              ),
              if (_isCollector)
                FilledButton.icon(
                  onPressed: _openCreateBillScreen,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('New Bill'),
                  style: FilledButton.styleFrom(
                    backgroundColor: BillangColors.teal,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    minimumSize: const Size(0, 36),
                    side: const BorderSide(
                      color: BillangColors.ink,
                      width: 1.8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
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
                  Text(
                    _error!,
                    style: const TextStyle(color: BillangColors.muted),
                  ),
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
            for (final bill in _bills) ...[
              _BillTile(
                bill: bill,
                isCollector: _isCollector,
                formattedDueDate: _formatShortDate(bill['due_date'] as String),
                formattedPaidDate: bill['paid_to_landlord_at'] != null
                    ? _formatMonthDay(bill['paid_to_landlord_at'] as String)
                    : _formatMonthDay(bill['due_date'] as String),
                daysUntil: _daysUntil(bill['due_date'] as String),
                onTap: () => _openBill(bill),
              ),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }
}

class _BillieReminderCard extends StatelessWidget {
  const _BillieReminderCard({required this.isCollector});

  final bool isCollector;

  @override
  Widget build(BuildContext context) {
    // Hardcoded placeholder strictly for Billie's speech bubble
    final String message = isCollector
        ? 'Collection is complete. Please pay the landlord and upload the receipt.'
        : 'Keep track of your room bills and record your share before the due date.';
    final String buttonLabel = isCollector
        ? 'Pay landlord'
        : 'Check upcoming bills';

    return BillangCard(
      color: BillangColors.goldSoft,
      boldBorder: true,
      raised: true,
      padding: const EdgeInsets.fromLTRB(8, 14, 14, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          const SizedBox(
            width: 108,
            height: 152,
            child: BillieArtwork(
              pose: BilliePose.calendar,
              transparentBackground: true,
            ),
          ),
          const SizedBox(width: 2),
          Expanded(
            child: _BillieSpeechBubble(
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
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      height: 1.32,
                      color: BillangColors.ink,
                    ),
                  ),
                  const SizedBox(height: 12),
                  BillangButton(
                    label: buttonLabel,
                    onPressed: () {},
                    height: 40,
                    fontSize: 14,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BillieSpeechBubble extends StatelessWidget {
  const _BillieSpeechBubble({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _SpeechBubblePainter(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 14, 16, 14),
        child: child,
      ),
    );
  }
}

class _SpeechBubblePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const tailWidth = 10.0;
    const radius = 20.0;
    const tailHeight = 18.0;

    final left = tailWidth;
    final right = size.width;
    final top = 0.0;
    final bottom = size.height;
    final tailCenterY = (bottom - 34).clamp(radius + 14, bottom - radius - 10);

    final path = Path()
      ..moveTo(left + radius, top)
      ..lineTo(right - radius, top)
      ..arcToPoint(
        Offset(right, top + radius),
        radius: const Radius.circular(radius),
      )
      ..lineTo(right, bottom - radius)
      ..arcToPoint(
        Offset(right - radius, bottom),
        radius: const Radius.circular(radius),
      )
      ..lineTo(left + radius, bottom)
      ..arcToPoint(
        Offset(left, bottom - radius),
        radius: const Radius.circular(radius),
      )
      ..lineTo(left, tailCenterY + tailHeight / 2)
      ..lineTo(0, tailCenterY)
      ..lineTo(left, tailCenterY - tailHeight / 2)
      ..lineTo(left, top + radius)
      ..arcToPoint(
        Offset(left + radius, top),
        radius: const Radius.circular(radius),
      )
      ..close();

    final fillPaint = Paint()
      ..color = BillangColors.paper
      ..style = PaintingStyle.fill;

    final borderPaint = Paint()
      ..color = BillangColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(path, fillPaint);
    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Collector stat card: tinted fill, same-hue border, hard bottom shadow.
/// Hierarchy: coloured label (16) > ink value (32, heavy) > muted note (14).
class _SummaryStatCard extends StatelessWidget {
  const _SummaryStatCard({
    required this.backgroundColor,
    required this.borderColor,
    required this.titleColor,
    required this.title,
    required this.value,
    required this.subtitle,
  });

  final Color backgroundColor;
  final Color borderColor;
  final Color titleColor;
  final String title;
  final String value;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor, width: 1.6),
        boxShadow: [
          BoxShadow(
            color: borderColor,
            offset: const Offset(0, 3),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: titleColor,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.6,
                height: 1.15,
                color: BillangColors.ink,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: BillangColors.muted,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

/// Roommate hero card: full-width teal, ink border + hard shadow, white text.
/// Hierarchy: label (17) > amount (52, heavy) > note (15) with status icon.
class _OwedHeroCard extends StatelessWidget {
  const _OwedHeroCard({
    required this.owed,
    required this.pending,
    required this.billCount,
  });

  final num owed;
  final num pending;
  final int billCount;

  @override
  Widget build(BuildContext context) {
    final hasPending = pending > 0;
    final note = hasPending
        ? "${formatPeso(pending)} is waiting for confirmation and isn't counted yet"
        : 'Across $billCount bill${billCount == 1 ? '' : 's'}';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: BillangColors.teal,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: BillangColors.ink, width: 2),
        boxShadow: const [
          BoxShadow(
            color: BillangColors.ink,
            offset: Offset(0, 3),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'You still owe',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: Colors.white.withValues(alpha: 0.92),
              height: 1.2,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatPeso(owed),
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.8,
                height: 1.1,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  hasPending
                      ? Icons.access_time_rounded
                      : Icons.receipt_long_rounded,
                  size: 14,
                  color: Colors.white.withValues(alpha: 0.92),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  note,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white.withValues(alpha: 0.92),
                    height: 1.3,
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

class _BillTile extends StatelessWidget {
  const _BillTile({
    required this.bill,
    required this.isCollector,
    required this.formattedDueDate,
    required this.formattedPaidDate,
    required this.daysUntil,
    required this.onTap,
  });

  final JsonMap bill;
  final bool isCollector;
  final String formattedDueDate;
  final String formattedPaidDate;
  final int daysUntil;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final category = bill['category'] as String;
    final title = bill['title'] as String;
    final share = (bill['share_amount'] as num?) ?? 0;
    final left = (bill['left_amount'] as num?) ?? 0;
    final pending = (bill['pending_amount'] as num?) ?? 0;
    final totalAmount = (bill['total_amount'] as num?) ?? 0;
    final collectedAmount = (bill['collected_amount'] as num?) ?? 0;
    final roomPending = (bill['room_pending_amount'] as num?) ?? 0;
    final pendingReviewCount = (bill['pending_review_count'] as int?) ?? 0;
    final paidToLandlord = bill['paid_to_landlord_at'] != null;

    final String dueLabel = paidToLandlord
        ? 'Paid $formattedPaidDate'
        : daysUntil == 0
        ? 'Due today'
        : 'Due $formattedDueDate';

    final String subtitleText;
    final String rightAmountText;
    final StatusPill statusPill;

    if (isCollector) {
      final String secondLine = paidToLandlord
          ? 'receipt saved'
          : pendingReviewCount > 0
          ? '$pendingReviewCount to review'
          : (totalAmount > 0 && collectedAmount >= totalAmount)
          ? 'collection complete'
          : '${formatPeso((totalAmount - collectedAmount).clamp(0, double.infinity))} left to collect';

      subtitleText = '$dueLabel ·\n$secondLine';
      rightAmountText = paidToLandlord
          ? '${formatPeso(totalAmount)} / ${formatPeso(totalAmount)}'
          : '${formatPeso(collectedAmount)} / ${formatPeso(totalAmount)}';

      if (paidToLandlord) {
        statusPill = const StatusPill(
          label: 'Paid to landlord',
          icon: Icons.check_rounded,
          backgroundColor: BillangColors.teal,
          foregroundColor: Colors.white,
        );
      } else if (roomPending > 0) {
        statusPill = StatusPill(
          label: 'Review ${formatPeso(roomPending)}',
          icon: Icons.access_time_rounded,
          backgroundColor: BillangColors.goldSoft,
          foregroundColor: const Color(0xFF7A5600),
        );
      } else if (totalAmount > 0 && collectedAmount >= totalAmount) {
        statusPill = const StatusPill(
          label: 'Landlord not paid',
          backgroundColor: BillangColors.gold,
          foregroundColor: BillangColors.ink,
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
    } else {
      subtitleText = '$dueLabel ·\nyour share ${formatPeso(share)}';
      rightAmountText = '${formatPeso(paidToLandlord ? 0 : left)} left';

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
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitleText,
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
                  rightAmountText,
                  style: const TextStyle(
                    fontSize: 15.5,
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

class _RecordPaymentSheet extends StatefulWidget {
  const _RecordPaymentSheet({
    required this.client,
    required this.bill,
    required this.maxAmount,
    required this.isCollector,
  });

  final SupabaseClient client;
  final JsonMap bill;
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
        params: {'target_bill': widget.bill['id'], 'pay_amount': amount},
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

class ContributionReviewCard extends StatelessWidget {
  const ContributionReviewCard({
    required this.payment,
    required this.name,
    required this.onConfirm,
    super.key,
  });
  final JsonMap payment;
  final String name;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final details = payment['bill_payment_details'] as JsonMap?;
    final method = const {
      'gcash': 'GCash',
      'cash': 'Cash',
      'maya': 'Maya',
      'bank': 'Bank',
    }[details?['method']];
    final reference = details?['reference_number'];
    return BillangCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            name,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
          ),
          if (method != null) Text(method),
          if (reference != null) Text('Reference · $reference'),
          const SizedBox(height: 10),
          BillangButton(
            label: "Confirm ${formatPeso(payment['amount'])}",
            onPressed: onConfirm,
          ),
        ],
      ),
    );
  }
}
