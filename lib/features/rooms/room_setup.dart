import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/app_helpers.dart';
import '../../core/widgets/billang_bottom_nav.dart';
import '../../core/widgets/billang_widgets.dart';
import '../../core/widgets/billie_artwork.dart';
import '../home/home_screen.dart';
import '../kuryente/kuryente_screen.dart';
import '../reminders/reminder_screen.dart';

class RoomSetup extends StatefulWidget {
  const RoomSetup({required this.client, super.key});
  final SupabaseClient client;

  @override
  State<RoomSetup> createState() => _RoomSetupState();
}

class _RoomSetupState extends State<RoomSetup> {
  final invite = TextEditingController();
  List<dynamic> rooms = [];
  List<dynamic> members = [];
  Map<String, dynamic>? room;
  bool busy = true;
  String? loadError;
  String? pendingRoom;
  int tabIndex = 0;

  SupabaseClient get client => widget.client;
  String? get userId => client.auth.currentUser?.id;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    invite.dispose();
    super.dispose();
  }

  Future<void> load({
    Future<String> Function()? action,
    String? selected,
  }) async {
    setState(() => busy = true);
    try {
      if (action != null) pendingRoom = await action();
      final available = await client
          .from('rooms')
          .select('id,name,collector_id,invite_code,capacity')
          .order('name');
      final target = selected ?? pendingRoom ?? room?['id'];
      final active =
          available.where((row) => row['id'] == target).firstOrNull ??
          available.firstOrNull;
      final dynamic rawRoster = active == null
          ? <dynamic>[]
          : await client.rpc<dynamic>(
              'billang_roster',
              params: {'target_room': active['id']},
            );
      final roster = (rawRoster as List<dynamic>)
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        rooms = available;
        room = active;
        members = roster;
        pendingRoom = null;
        loadError = null;
      });
    } on PostgrestException catch (error) {
      if (mounted) reportError(error.message, action != null);
    } catch (_) {
      if (mounted) {
        reportError(
          'Could not load your room. Please try again.',
          action != null,
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void reportError(String message, bool mutation) {
    if (mutation && pendingRoom == null) {
      showBillangNotice(context, message);
    } else {
      setState(() => loadError = message);
    }
  }

  Future<void> createRoom() async {
    final details = await showDialog<({String name, int capacity})>(
      context: context,
      builder: (_) => const _CreateRoomDialog(),
    );
    if (!mounted || details == null || busy) return;
    await load(
      action: () => client.rpc<String>(
        'create_billang_room',
        params: {'room_name': details.name, 'room_capacity': details.capacity},
      ),
    );
  }

  void joinRoom() {
    if (busy) return;
    final code = invite.text.trim().toUpperCase();
    if (!RegExp(r'^BLG-[0-9A-F]{12}$').hasMatch(code)) {
      showBillangNotice(
        context,
        'Enter the full invite code from your collector.',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    load(
      action: () =>
          client.rpc<String>('join_billang_room', params: {'code': code}),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ColoredBox(
            color: BillangColors.cream,
            child: Column(
              children: [
                if (busy)
                  const LinearProgressIndicator(
                    minHeight: 2,
                    color: BillangColors.teal,
                  ),
                if (room != null && loadError == null)
                  Flexible(
                    flex: tabIndex == 3 ? 1 : 0,
                    fit: tabIndex == 3 ? FlexFit.tight : FlexFit.loose,
                    child: Offstage(
                      offstage: tabIndex != 3,
                      child: SizedBox(
                        height: tabIndex == 3 ? null : 0,
                        child: ReminderScreen(
                          client: client,
                          rooms: rooms,
                          room: room!,
                          onSelectTab: selectTab,
                          visible: tabIndex == 3,
                        ),
                      ),
                    ),
                  ),
                if (tabIndex != 3 || room == null || loadError != null)
                  Expanded(
                    child: room != null && loadError == null && tabIndex != 4
                        ? switch (tabIndex) {
                            0 || 1 => HomeScreen(
                              key: ValueKey(tabIndex),
                              client: client,
                              room: room!,
                              billsOnly: tabIndex == 1,
                              onSelectTab: selectTab,
                            ),
                            2 => KuryenteScreen(client: client, room: room!),
                            _ => const SizedBox.shrink(),
                          }
                        : LayoutBuilder(
                            builder: (context, bounds) => SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(
                                20,
                                26,
                                20,
                                18,
                              ),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: (bounds.maxHeight - 44).clamp(
                                    0.0,
                                    double.infinity,
                                  ),
                                ),
                                child: IntrinsicHeight(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: loadError != null
                                        ? [
                                            Text(loadError!),
                                            const SizedBox(height: 12),
                                            BillangButton(
                                              label: 'Try again',
                                              onPressed: busy
                                                  ? null
                                                  : () => load(),
                                            ),
                                          ]
                                        : room != null
                                        ? roomHome(room!)
                                        : busy
                                        ? [
                                            const Center(
                                              child:
                                                  CircularProgressIndicator(),
                                            ),
                                          ]
                                        : setup(),
                                  ),
                                ),
                              ),
                            ),
                          ),
                  ),
                if (room != null && loadError == null)
                  BillangBottomNav(currentIndex: tabIndex, onSelect: selectTab),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  void selectTab(int index) => setState(() => tabIndex = index);

  List<Widget> setup() => [
    Row(
      children: [
        for (var step = 0; step < 2; step++) ...[
          if (step != 0) const SizedBox(width: 7),
          Expanded(
            child: Container(
              height: 5,
              decoration: BoxDecoration(
                color: BillangColors.teal,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ],
      ],
    ),
    const SizedBox(height: 8),
    const Text(
      'Last Step · Room',
      style: TextStyle(fontSize: 12, color: BillangColors.muted),
    ),
    const SizedBox(height: 22),
    const Text('Sino ang kasama mo\nsa room?', style: _heading),
    const SizedBox(height: 8),
    const Text(
      'Start a new room, or join one your roommate already made. Each room has one collector.',
      style: TextStyle(color: BillangColors.muted),
    ),
    const SizedBox(height: 24),
    _RoomCard(
      raised: true,
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: busy ? null : createRoom,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const _RoomIcon(icon: Icons.add, color: BillangColors.gold),
              const SizedBox(width: 12),
              const Expanded(
                child: _CardHeading(
                  title: 'Create a room',
                  subtitle: 'You collect from roommates and pay the landlord.',
                  badge: 'You become the collector',
                  badgeColor: BillangColors.goldSoft,
                ),
              ),
              const Icon(Icons.chevron_right, color: BillangColors.ink),
            ],
          ),
        ),
      ),
    ),
    const SizedBox(height: 12),
    _RoomCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              _RoomIcon(icon: Icons.people_outline, color: BillangColors.mint),
              SizedBox(width: 12),
              Expanded(
                child: _CardHeading(
                  title: 'Join with invite code',
                  badge: 'You join as a roommate',
                  badgeColor: BillangColors.mint,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text('Invite code from your collector', style: _label),
          const SizedBox(height: 5),
          TextField(
            controller: invite,
            enabled: !busy,
            onSubmitted: (_) => joinRoom(),
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              letterSpacing: 2,
            ),
            decoration: const InputDecoration(
              hintText: 'BLG-…',
              contentPadding: EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 10,
              ),
              enabledBorder: OutlineInputBorder(
                borderSide: BorderSide(color: BillangColors.teal),
                borderRadius: BorderRadius.all(Radius.circular(12)),
              ),
            ),
          ),
          const SizedBox(height: 10),
          BillangButton(label: 'Join room', onPressed: busy ? null : joinRoom),
        ],
      ),
    ),
    const Spacer(),
    const SizedBox(height: 24),
    Row(
      children: [
        const Icon(Icons.lock_outline, size: 16, color: BillangColors.muted),
        const SizedBox(width: 8),
        const Expanded(
          child: Text(
            'Only people in your room can see its bills and receipts.',
            style: TextStyle(color: BillangColors.muted, fontSize: 12),
          ),
        ),
        IconButton(
          tooltip: 'Log out',
          onPressed: busy ? null : signOut,
          icon: const Icon(Icons.logout, size: 20),
        ),
      ],
    ),
  ];

  List<Widget> roomHome(Map<String, dynamic> active) {
    final name = active['name'] as String;
    final collector = active['collector_id'] as String;
    final capacity = active['capacity'] as int;
    final code = active['invite_code'] as String;
    final isCollector = collector == userId;
    final remaining = capacity - members.length;
    return [
      Row(
        children: [
          Expanded(
            child: Text(
              isCollector ? '$name is ready!' : name,
              style: _heading,
            ),
          ),
          PopupMenuButton<String>(
            enabled: !busy,
            onSelected: (value) {
              if (value == 'logout') {
                signOut();
              } else if (value == 'refresh') {
                load();
              } else {
                load(selected: value);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'refresh',
                child: Text('Refresh roommates'),
              ),
              for (final rawOther in rooms)
                if ((rawOther as Map<String, dynamic>)['id'] != active['id'])
                  PopupMenuItem(
                    value: rawOther['id'] as String,
                    child: Text(rawOther['name'] as String),
                  ),
              const PopupMenuItem(value: 'logout', child: Text('Log out')),
            ],
          ),
        ],
      ),
      Text(
        '${capacity - 1} roommate slots',
        style: const TextStyle(color: BillangColors.muted),
      ),
      const SizedBox(height: 14),
      _RoomCard(
        raised: true,
        color: BillangColors.goldSoft,
        padding: const EdgeInsets.fromLTRB(6, 12, 14, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const SizedBox(
              width: 96,
              height: 112,
              child: BillieArtwork(transparentBackground: true),
            ),
            const SizedBox(width: 2),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _BillieSpeechBubble(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'BILLIE SAYS',
                        style: TextStyle(
                          color: BillangColors.teal,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        isCollector
                            ? 'Share the code below. You’re the collector, so you’ll confirm payments.'
                            : 'You’re in! Your collector will confirm payments for the room.',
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
            ),
          ],
        ),
      ),
      if (isCollector) ...[
        const SizedBox(height: 12),
        _RoomCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('INVITE CODE', style: _label),
              const SizedBox(height: 4),
              SelectableText(
                code,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  FilledButton.icon(
                    onPressed: () => copy(code),
                    icon: const Icon(Icons.copy, size: 16),
                    label: const Text('Copy code'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => share(name, code),
                    icon: const Icon(Icons.ios_share, size: 17),
                    label: const Text('Share to chat'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 16),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text(
            'Roommates',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
          ),
          Text(
            '${members.length} of $capacity joined',
            style: const TextStyle(color: BillangColors.muted),
          ),
        ],
      ),
      for (final rawMember in members) ...[
        const SizedBox(height: 8),
        _memberRow(rawMember as Map<String, dynamic>, collector),
      ],
      if (remaining > 0) ...[
        const SizedBox(height: 8),
        _RoomCard(
          child: Row(
            children: [
              const Icon(Icons.person_add_alt_1, color: BillangColors.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Waiting for $remaining more', style: _label),
                    Text(
                      isCollector
                          ? 'Send them the code'
                          : 'Your collector can invite them',
                      style: const TextStyle(
                        color: BillangColors.muted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ];
  }

  Widget _memberRow(Map<String, dynamic> member, String collector) {
    final id = member['member_id'];
    final name = member['display_name'] as String;
    final isCollector = id == collector;
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .take(2)
        .map((word) => String.fromCharCode(word.runes.first).toUpperCase())
        .join();
    return _RoomCard(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: isCollector
                ? BillangColors.gold
                : BillangColors.mint,
            foregroundColor: BillangColors.ink,
            child: Text(initials),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(id == userId ? '$name (you)' : name, style: _label),
                Text(
                  isCollector ? 'Collector' : 'Roommate',
                  style: const TextStyle(
                    color: BillangColors.muted,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          _Badge(
            isCollector ? 'Collector' : '✓ Joined',
            color: isCollector
                ? BillangColors.gold.withValues(alpha: 0.35)
                : BillangColors.mint,
          ),
        ],
      ),
    );
  }

  Future<void> copy(
    String code, {
    String message = 'Invite code copied.',
  }) async {
    try {
      await Clipboard.setData(ClipboardData(text: code));
      if (mounted) showBillangNotice(context, message);
    } catch (_) {
      if (mounted)
        showBillangNotice(context, 'Could not copy the invite code.');
    }
  }

  Future<void> share(String name, String code) async {
    final message = 'Join $name on Billang with invite code $code.';
    try {
      await const MethodChannel('billang/share')
          .invokeMethod<void>('share', message);
    } on MissingPluginException {
      await copy(
        message,
        message: 'Invite copied. Paste it in your group chat.',
      );
    } on PlatformException {
      if (mounted) {
        showBillangNotice(
          context,
          'Could not open sharing. You can copy the invite code.',
        );
      }
    }
  }

  Future<void> signOut() async {
    try {
      await client.auth.signOut();
    } catch (_) {
      if (mounted) showBillangNotice(context, 'Could not log out. Try again.');
    }
  }
}

const _heading = TextStyle(
  fontSize: 27,
  height: 1.1,
  color: BillangColors.ink,
  fontFamily: 'Baloo 2',
  fontWeight: FontWeight.w900,
);
const _label = TextStyle(color: BillangColors.ink, fontWeight: FontWeight.w700);

class _RoomCard extends StatelessWidget {
  const _RoomCard({
    required this.child,
    this.raised = false,
    this.color = BillangColors.paper,
    this.padding = const EdgeInsets.all(14),
  });
  final Widget child;
  final bool raised;
  final Color color;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      boxShadow: raised
          ? const [BoxShadow(color: BillangColors.ink, offset: Offset(0, 3))]
          : null,
    ),
    child: Material(
      color: color,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: raised
              ? BillangColors.ink
              : BillangColors.muted.withValues(alpha: 0.55),
          width: raised ? 1.6 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    ),
  );
}

class _BillieSpeechBubble extends StatelessWidget {
  const _BillieSpeechBubble({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _SpeechBubblePainter(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 12, 14, 12),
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
    final tailCenterY = (bottom - 28).clamp(radius + 14, bottom - radius - 10);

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

class _Badge extends StatelessWidget {
  const _Badge(this.text, {required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      text,
      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
    ),
  );
}

class _RoomIcon extends StatelessWidget {
  const _RoomIcon({required this.icon, required this.color});
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 48,
    height: 48,
    decoration: BoxDecoration(
      color: color,
      border: Border.all(color: BillangColors.ink),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Icon(
      icon,
      color: color == BillangColors.mint
          ? BillangColors.teal
          : BillangColors.ink,
    ),
  );
}

class _CardHeading extends StatelessWidget {
  const _CardHeading({
    required this.title,
    this.subtitle,
    required this.badge,
    required this.badgeColor,
  });
  final String title;
  final String? subtitle;
  final String badge;
  final Color badgeColor;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
      ),
      if (subtitle != null)
        Text(
          subtitle!,
          style: const TextStyle(fontSize: 12, color: BillangColors.muted),
        ),
      const SizedBox(height: 4),
      _Badge(badge, color: badgeColor),
    ],
  );
}

class _CreateRoomDialog extends StatefulWidget {
  const _CreateRoomDialog();

  @override
  State<_CreateRoomDialog> createState() => _CreateRoomDialogState();
}

class _CreateRoomDialogState extends State<_CreateRoomDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  int _capacity = 4;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context)
        .pop((name: _nameController.text.trim(), capacity: _capacity));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: BillangColors.paper,
      title: const Text(
        'Create a room',
        style: TextStyle(fontWeight: FontWeight.w900, color: BillangColors.ink),
      ),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Room name',
                hintText: 'Room 3B',
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Enter a room name' : null,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              initialValue: _capacity,
              decoration: const InputDecoration(
                labelText: 'Total people (including you)',
              ),
              items: [
                for (var count = 2; count <= 15; count++)
                  DropdownMenuItem(value: count, child: Text('$count people')),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _capacity = value);
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(
            'Cancel',
            style: TextStyle(color: BillangColors.muted),
          ),
        ),
        FilledButton(
          onPressed: _submit,
          style: FilledButton.styleFrom(backgroundColor: BillangColors.teal),
          child: const Text('Create'),
        ),
      ],
    );
  }
}
