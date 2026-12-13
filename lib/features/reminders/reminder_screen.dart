import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/utils/app_helpers.dart';
import '../../core/widgets/billie_artwork.dart';
import '../bills/bills_paid_screen.dart';
import '../bills/collector_bill_screen.dart';
import '../bills/roommate_bill_screen.dart';
import 'reminder_notifications.dart';

typedef _Bill = Map<String, dynamic>;
typedef _Reminder = ({
  _Bill bill,
  DateTime date,
  String message,
  String? action,
  bool paid,
});

const _ink = Color(0xFF2B1A17);
const _muted = Color(0xFF6B5650);
const _teal = Color(0xFF117A72);
const _paper = Color(0xFFFFFDF8);
const _cream = Color(0xFFFBF5E9);
const _border = Color(0xFFE9DCC3);
const _mint = Color(0xFFDCEFEA);
const _offsets = [-3, 0, 1];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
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

DateTime _day(DateTime date, [int offset = 0]) =>
    DateTime(date.year, date.month, date.day + offset);
DateTime _atEight(DateTime due, int offset) =>
    DateTime(due.year, due.month, due.day + offset, 8);
String _dateLabel(DateTime d) =>
    '${_weekdays[d.weekday - 1]}, ${_months[d.month - 1]} ${d.day}';
String _stamp(DateTime d) =>
    '${_dateLabel(d)} \u00b7 ${d.hour % 12 == 0 ? 12 : d.hour % 12}:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
String _amount(num value) =>
    formatPeso(value).replaceFirst('\u20b1 ', '\u20b1');
String _dueMessage(String title, int offset, num left) {
  final when = switch (offset) {
    -3 => 'is due in 3 days',
    0 => 'is due today',
    _ => 'was due yesterday',
  };
  return '$title $when. You still have ${_amount(left)} to contribute.';
}

class ReminderScreen extends StatefulWidget {
  const ReminderScreen({
    required this.client,
    required this.rooms,
    required this.room,
    required this.onSelectTab,
    required this.visible,
    super.key,
  });
  final SupabaseClient client;
  final List<dynamic> rooms;
  final Map<String, dynamic> room;
  final ValueChanged<int> onSelectTab;
  final bool visible;

  @override
  State<ReminderScreen> createState() => _ReminderScreenState();
}

class _ReminderScreenState extends State<ReminderScreen>
    with WidgetsBindingObserver {
  late final Timer _timer;
  late final String _user = widget.client.auth.currentUser!.id;
  List<_Reminder> _entries = [];
  bool _enabled = false;
  bool _changing = false;
  bool _loading = true;
  String? _openedBill;
  String? _deviceToken;
  bool _syncing = false;
  bool _failed = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    reminderDataChanged.addListener(_invalidate);
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(_refresh());
      }
    });
    unawaited(_refresh());
  }

  @override
  void didUpdateWidget(covariant ReminderScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.room['id'] != widget.room['id']) {
      _entries = [];
      _loading = true;
      _invalidate();
    } else if (!oldWidget.visible && widget.visible) {
      unawaited(_refresh());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refresh());
  }

  @override
  void dispose() {
    _timer.cancel();
    reminderDataChanged.removeListener(_invalidate);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _invalidate() {
    _generation++;
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    if (_syncing) return;
    _syncing = true;
    final generation = _generation;
    final selectedRoom = widget.room['id'];
    try {
      if (supportsPhoneReminders) {
        final opened = await reminderChannel.invokeMethod<Object>('consumeTap');
        if (opened is String) _openedBill = opened;
        if (_openedBill != null && mounted) widget.onSelectTab(3);
      }
      final enabled =
          supportsPhoneReminders &&
          (await reminderChannel.invokeMethod<bool>('enabled', _user) ?? false);
      final rows = await widget.client
          .from('bills')
          .select(
            'id,room_id,title,category,total_amount,due_date,paid_to_landlord_at,'
            'bill_shares(user_id,share_amount,confirmed_amount),'
            'bill_payments(*)',
          )
          .inFilter('room_id', [for (final room in widget.rooms) room['id']]);
      if (!mounted ||
          generation != _generation ||
          widget.client.auth.currentUser?.id != _user) {
        return;
      }

      final tapped = rows.where((row) => row['id'] == _openedBill).firstOrNull;
      _openedBill = null;
      if (tapped != null) {
        unawaited(
          _open((
            bill: tapped,
            date: DateTime.now(),
            message: '',
            action: null,
            paid: tapped['paid_to_landlord_at'] != null,
          )),
        );
      }
      final now = DateTime.now();
      final entries = <_Reminder>[];
      final schedules = <Map<String, Object>>[];
      for (final bill in rows) {
        final title = bill['title'] as String;
        final due = DateTime.parse(bill['due_date'] as String);
        final paidAt = DateTime.tryParse(
          bill['paid_to_landlord_at'] as String? ?? '',
        )?.toLocal();
        final shares = List<_Bill>.from(bill['bill_shares'] as List);
        final mine = shares.where((row) => row['user_id'] == _user).firstOrNull;
        final payments = List<_Bill>.from(bill['bill_payments'] as List);
        final room = widget.rooms.firstWhere((r) => r['id'] == bill['room_id']);
        final collector = room['collector_id'] == _user;
        final pending = payments
            .where(
              (p) =>
                  p['status'] == 'pending' &&
                  (collector || p['user_id'] == _user),
            )
            .toList();
        final confirmed = mine?['confirmed_amount'] as num? ?? 0;
        final share = mine?['share_amount'] as num? ?? 0;
        final reserved = payments
            .where((p) => p['user_id'] == _user && p['status'] == 'pending')
            .fold<num>(0, (sum, p) => sum + (p['amount'] as num));
        final left =
            ((share - confirmed - reserved) * 100).round().clamp(
              0,
              10000000000,
            ) /
            100;
        final current = selectedRoom == bill['room_id'];

        if (paidAt != null) {
          if (current) {
            entries.add((
              bill: bill,
              date: paidAt,
              message: 'Paid to landlord. $title payment is recorded.',
              action: null,
              paid: true,
            ));
          }
          continue;
        }
        if (current && pending.isNotEmpty) {
          final timestamp = pending
              .map((p) => DateTime.parse(p['created_at'] as String).toLocal())
              .reduce((a, b) => a.isAfter(b) ? a : b);
          entries.add((
            bill: bill,
            date: timestamp,
            message: collector
                ? '$title has ${pending.length} ${pending.length == 1 ? 'contribution' : 'contributions'} to review.'
                : 'Your ${_amount(reserved)} $title contribution is waiting for collector confirmation.',
            action: collector ? 'Review contributions' : null,
            paid: false,
          ));
        }
        // Collector payment confirmations are shown in the feed alongside payment receipts.
        if (current && !collector) {
          for (final payment in payments.where(
            (p) =>
                p['user_id'] == _user &&
                (p['status'] == 'confirmed' || p['status'] == 'rejected'),
          )) {
            final date = DateTime.tryParse(
              (payment['rejected_at'] ??
                      payment['confirmed_at'] ??
                      payment['created_at'])
                  as String,
            )?.toLocal();
            if (date != null) {
              entries.add((
                bill: bill,
                date: date,
                message:
                    'Your ${_amount(payment['amount'] as num)} $title contribution was ${payment['status']}.${payment['rejection_reason'] == null ? '' : ' Reason: ${payment['rejection_reason']}'}',
                action: null,
                paid: false,
              ));
            }
          }
        }
        if (left == 0) continue;
        for (final offset in _offsets) {
          final date = _atEight(due, offset);
          if (!_day(date).isBefore(_day(now))) {
            schedules.add({
              'key': '${bill['id']}:$offset',
              'time': date.millisecondsSinceEpoch,
              'due': bill['due_date'] as String,
              'message': offset < 0
                  ? '$title is due in 3 days. Open Billang to check your share.'
                  : offset == 0
                  ? '$title is due today. Open Billang to check your share.'
                  : '$title was due yesterday. Open Billang to check your share.',
            });
          }
        }
        final days = DateTime.utc(
          due.year,
          due.month,
          due.day,
        ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
        if (current && days <= 3) {
          final offset = days > 0
              ? -3
              : days == 0
              ? 0
              : 1;
          final message = days == 3 || days == 0 || days == -1
              ? _dueMessage(title, offset, left)
              : days > 0
              ? '$title is due in $days ${days == 1 ? 'day' : 'days'}. You still have ${_amount(left)} to contribute.'
              : '$title is overdue. You still have ${_amount(left)} to contribute.';
          entries.add((
            bill: bill,
            date: _atEight(due, offset),
            message: message,
            action: collector ? 'Record my share' : 'Record ${_amount(left)}',
            paid: false,
          ));
        }
      }
      entries.sort((a, b) => b.date.compareTo(a.date));
      setState(() {
        _entries = entries;
        _enabled = enabled;
        _loading = false;
        _failed = false;
      });
      if (supportsPhoneReminders && !_changing) {
        schedules.sort(
          (a, b) => (a['time'] as int).compareTo(b['time'] as int),
        );
        if (enabled &&
            schedules.isNotEmpty &&
            defaultTargetPlatform == TargetPlatform.android) {
          try {
            _deviceToken ??= await widget.client.rpc<String>(
              'my_reminder_token',
            );
          } on PostgrestException catch (error) {
            if (error.code != 'PGRST202') rethrow;
            // An older server can still supply the in-app feed.
            schedules.clear();
          }
          if (!mounted ||
              generation != _generation ||
              widget.client.auth.currentUser?.id != _user) {
            return;
          }
          for (final item in schedules) {
            item['token'] = _deviceToken!;
            item['url'] = const String.fromEnvironment('SUPABASE_URL');
            item['apiKey'] = const String.fromEnvironment(
              'SUPABASE_PUBLISHABLE_KEY',
            );
          }
        }
        await reminderChannel.invokeMethod<void>('sync', {
          'user': _user,
          'items': enabled ? schedules.take(60).toList() : [],
        });
      }
    } catch (error) {
      debugPrint('Could not refresh Billie reminders (${error.runtimeType}).');
      if (mounted && generation == _generation) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    } finally {
      _syncing = false;
      if (mounted && generation != _generation) unawaited(_refresh());
    }
  }

  Future<void> _toggle(bool enabled) async {
    setState(() => _changing = true);
    try {
      final allowed =
          await reminderChannel.invokeMethod<bool>('setEnabled', {
            'user': _user,
            'enabled': enabled,
          }) ??
          false;
      if (!mounted) return;
      setState(() => _enabled = allowed);
      if (enabled && !allowed) {
        showBillangNotice(
          context,
          'Allow Billang notifications in your phone settings.',
        );
      }
    } on PlatformException {
      if (mounted) {
        showBillangNotice(
          context,
          'Could not change phone reminders. Try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _changing = false);
        _generation++;
        unawaited(_refresh());
      }
    }
  }

  Future<void> _open(_Reminder entry) async {
    final client = widget.client;
    final room = Map<String, dynamic>.from(
      widget.rooms.firstWhere((r) => r['id'] == entry.bill['room_id']) as Map,
    );
    final select = widget.onSelectTab;
    final due =
        'Due ${_dateLabel(DateTime.parse(entry.bill['due_date'] as String))}';
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) {
          if (entry.paid) {
            return BillsPaidScreen(
              client: client,
              bill: entry.bill,
              room: room,
              onSelectTab: select,
            );
          }
          if (room['collector_id'] == _user) {
            return CollectorBillScreen(
              client: client,
              bill: entry.bill,
              room: room,
              dueLabel: due,
              onSelectTab: select,
            );
          }
          return RoommateBillScreen(
            client: client,
            bill: entry.bill,
            room: room,
            dueLabel: due,
            onSelectTab: select,
            openContribution: entry.action != null,
          );
        },
      ),
    );
    if (mounted) unawaited(_refresh());
  }

  @override
  Widget build(BuildContext context) {
    final today = _day(DateTime.now());
    final current = _entries
        .where((e) => !_day(e.date).isBefore(today) || e.action != null)
        .toList();
    final earlier = _entries
        .where((e) => _day(e.date).isBefore(today) && e.action == null)
        .toList();
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.apply(fontFamily: 'Inter', bodyColor: _ink),
      ),
      child: ColoredBox(
        color: _cream,
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
            children: [
              const Text(
                'Paalala ni Billie',
                style: TextStyle(
                  fontFamily: 'Baloo 2',
                  fontWeight: FontWeight.w800,
                  fontSize: 26,
                  height: 1.1,
                  color: _ink,
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                "Reminders stop once you've done the action.",
                style: TextStyle(color: _muted, fontSize: 13),
              ),
              const SizedBox(height: 12),
              if (_loading) const LinearProgressIndicator(color: _teal),
              if (_failed)
                TextButton(
                  onPressed: _refresh,
                  child: const Text('Could not refresh reminders. Try again.'),
                ),
              if (!_loading && !_failed && _entries.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'No reminders yet.',
                    style: TextStyle(color: _muted),
                  ),
                ),
              if (current.isNotEmpty) ...[
                const _SectionLabel('TODAY'),
                for (final entry in current)
                  _ReminderCard(entry: entry, open: () => _open(entry)),
              ],
              if (earlier.isNotEmpty) ...[
                const SizedBox(height: 6),
                const _SectionLabel('EARLIER'),
                for (final entry in earlier)
                  _ReminderCard(entry: entry, open: () => _open(entry)),
              ],
              const SizedBox(height: 6),
              const _NudgeSchedule(),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 9,
                ),
                decoration: _panel(),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Push reminders',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            supportsPhoneReminders
                                ? 'If push is off or late, this screen still shows the latest status.'
                                : 'Phone notifications are available in the mobile app.',
                            style: const TextStyle(fontSize: 12, color: _muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Switch(
                      value: _enabled,
                      activeThumbColor: _paper,
                      activeTrackColor: _teal,
                      onChanged:
                          supportsPhoneReminders && !_changing && !_loading
                          ? _toggle
                          : null,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

BoxDecoration _panel({
  bool raised = false,
  Color fill = _paper,
  Color border = _border,
}) => BoxDecoration(
  color: fill,
  borderRadius: BorderRadius.circular(20),
  border: Border.all(color: raised ? _ink : border, width: raised ? 2 : 1),
  boxShadow: raised
      ? const [BoxShadow(color: _ink, offset: Offset(0, 3))]
      : null,
);

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      label,
      style: const TextStyle(
        color: _muted,
        letterSpacing: .55,
        fontSize: 11,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class _ReminderCard extends StatelessWidget {
  const _ReminderCard({required this.entry, required this.open});
  final _Reminder entry;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) {
    final actionable = entry.action != null;
    final headline = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFFF6E7C9),
            border: Border.all(color: _ink, width: 1),
          ),
          child: ClipOval(
            child: Transform.scale(
              scale: 1.25,
              alignment: const Alignment(-0.15, -0.55),
              child: BillieArtwork(
                pose: entry.paid
                    ? BilliePose.paid
                    : entry.date.isBefore(_day(DateTime.now())) &&
                          entry.action != null
                    ? BilliePose.overdue
                    : BilliePose.calendar,
                transparentBackground: true,
              ),
            ),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                entry.message,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                entry.paid ? _dateLabel(entry.date) : _stamp(entry.date),
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: _panel(raised: actionable),
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (actionable) headline else InkWell(onTap: open, child: headline),
            if (actionable) ...[
              const SizedBox(height: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _teal,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 45),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                    side: const BorderSide(color: _ink, width: 2),
                  ),
                  textStyle: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                onPressed: open,
                child: Text(entry.action!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _NudgeSchedule extends StatelessWidget {
  const _NudgeSchedule();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(13),
    decoration: _panel(fill: _mint, border: _teal),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'When Billie nudges you',
          style: TextStyle(
            color: Color(0xFF0B5550),
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (final (index, label) in [
              '3 days\nbefore',
              'On the\ndue date',
              '1 day\nafter',
            ].indexed) ...[
              if (index > 0) const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 7,
                    horizontal: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _paper,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    ),
  );
}
