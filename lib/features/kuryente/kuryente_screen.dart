import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/app_helpers.dart';
import '../../core/widgets/billang_widgets.dart';
import '../../tipid/tipid_screen.dart';
import 'kuryente_models.dart';
import 'kwh_per_day_screen.dart';

typedef JsonMap = Map<String, dynamic>;

class KuryenteScreen extends StatefulWidget {
  const KuryenteScreen({
    required this.client,
    required this.room,
    super.key,
  });

  final SupabaseClient client;
  final JsonMap room;

  @override
  State<KuryenteScreen> createState() => _KuryenteScreenState();
}

class _KuryenteScreenState extends State<KuryenteScreen> {
  late DateTime _startDate;
  late DateTime _endDate;

  final _startMeterController = TextEditingController();
  final _endMeterController = TextEditingController();
  final _rateController = TextEditingController();
  final _rateSourceController = TextEditingController();

  final _startMeterFocus = FocusNode();
  final _endMeterFocus = FocusNode();
  final _rateFocus = FocusNode();
  final _rateSourceFocus = FocusNode();

  bool _loading = true;
  bool _saving = false;
  bool _meterReset = false;
  bool _showPerDayScreen = false;

  int _memberCount = 1;
  int _summaryRequest = 0;
  var _readings = <KuryentePeriod>[];

  static String _extractRoomId(JsonMap room) {
    final nested = room['rooms'];
    final direct =
        room['id'] ?? room['room_id'] ?? (nested is Map ? nested['id'] : null);
    return (direct ?? '').toString();
  }

  String get _roomId => _extractRoomId(widget.room);

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _endDate = DateTime(now.year, now.month, now.day);
    _startDate = _endDate.subtract(const Duration(days: 30));

    for (final node in [
      _startMeterFocus,
      _endMeterFocus,
      _rateFocus,
      _rateSourceFocus,
    ]) {
      node.addListener(() {
        if (mounted) setState(() {});
      });
    }

    _fetchKuryenteData(prefillForm: true);
  }

  @override
  void didUpdateWidget(covariant KuryenteScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_extractRoomId(oldWidget.room) != _extractRoomId(widget.room)) {
      // Do not expose a different room's history to the insights route.
      _readings = [];
      _memberCount = 1;
      _fetchKuryenteData(prefillForm: true);
    }
  }

  @override
  void dispose() {
    _startMeterController.dispose();
    _endMeterController.dispose();
    _rateController.dispose();
    _rateSourceController.dispose();
    _startMeterFocus.dispose();
    _endMeterFocus.dispose();
    _rateFocus.dispose();
    _rateSourceFocus.dispose();
    super.dispose();
  }

  Future<void> _fetchKuryenteData({bool prefillForm = false}) async {
    final targetRoomId = _roomId;
    final request = ++_summaryRequest;
    bool isCurrent() => mounted && request == _summaryRequest;
    if (targetRoomId.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    setState(() => _loading = true);
    try {
      final raw = await widget.client.rpc<dynamic>(
        'billang_kuryente_summary',
        params: {'target_room': targetRoomId},
      );
      if (!isCurrent()) return;

      final data = JsonMap.from(raw as Map);
      final count = (data['member_count'] as num?)?.toInt() ?? 1;
      final latestBillTitle =
          (data['latest_electricity_bill_title'] ?? '').toString().trim();
      final rawReadings =
          (data['readings'] as Iterable<dynamic>?) ?? <dynamic>[];
      final parsedReadings = rawReadings
          .map((e) => KuryentePeriod.fromMap(JsonMap.from(e as Map)))
          .toList();

      setState(() {
        _memberCount = count < 1 ? 1 : count;
        _readings = parsedReadings;

        if (prefillForm) {
          if (parsedReadings.isNotEmpty) {
            final latest = parsedReadings.last;
            final nextStart = latest.endDate.add(const Duration(days: 1));
            _startDate = nextStart;
            if (_endDate.isBefore(_startDate)) {
              _endDate = _startDate.add(const Duration(days: 30));
            }
            _startMeterController.text = _formatCommas(latest.endKwh);
            _rateController.text = latest.ratePerKwh.toStringAsFixed(2);
            if (latest.rateSource.isNotEmpty) {
              _rateSourceController.text = latest.rateSource;
            } else if (latestBillTitle.isNotEmpty) {
              _rateSourceController.text = latestBillTitle;
            }
          } else if (latestBillTitle.isNotEmpty &&
              _rateSourceController.text.isEmpty) {
            _rateSourceController.text = latestBillTitle;
          }
        }
      });
    } on PostgrestException catch (e) {
      if (mounted && request == _summaryRequest) {
        showBillangNotice(context, e.message);
      }
    } catch (_) {
      if (!isCurrent()) return;
      // Fallback: still fetch live member count from billang_roster if summary RPC isn't deployed yet
      try {
        final dynamic rawRoster = await widget.client.rpc<dynamic>(
          'billang_roster',
          params: {'target_room': targetRoomId},
        );
        if (isCurrent() && rawRoster is Iterable) {
          final len = rawRoster.length;
          setState(() => _memberCount = len < 1 ? 1 : len);
        }
      } catch (_) {}
    } finally {
      if (isCurrent()) setState(() => _loading = false);
    }
  }

  int _parseWhole(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digits) ?? 0;
  }

  double _parseDecimal(String raw) {
    final cleaned = raw.replaceAll(',', '').trim();
    return double.tryParse(cleaned) ?? 0;
  }

  String _formatCommas(int value) {
    return value.toString().replaceAllMapped(
          RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
          (m) => '${m[1]},',
        );
  }

  String _formatMoney(double amount) {
    final fixed = amount.toStringAsFixed(2);
    final parts = fixed.split('.');
    final whole = parts[0].replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
    return '₱$whole.${parts[1]}';
  }

  String _formatPickerDate(DateTime date) {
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
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }

  int get _daysCount {
    final diff = DateTime(_endDate.year, _endDate.month, _endDate.day)
        .difference(DateTime(_startDate.year, _startDate.month, _startDate.day))
        .inDays;
    return diff < 1 ? 1 : diff;
  }

  int get _kwhUsed {
    if (_endMeterController.text.trim().isEmpty) return 0;
    final start = _parseWhole(_startMeterController.text);
    final end = _parseWhole(_endMeterController.text);
    if (end >= start) return end - start;
    if (_meterReset && start > 0) {
      final rollover = math.pow(10, start.toString().length).toInt();
      return (rollover - start) + end;
    }
    return 0;
  }

  double get _estimatedTotal => _kwhUsed * _parseDecimal(_rateController.text);

  double get _shareAmount =>
      _memberCount > 0 ? _estimatedTotal / _memberCount : _estimatedTotal;

  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart ? _startDate : _endDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_endDate.isBefore(_startDate)) {
          _endDate = _startDate.add(const Duration(days: 1));
        }
      } else {
        _endDate = picked;
        if (_startDate.isAfter(_endDate)) {
          _startDate = _endDate.subtract(const Duration(days: 1));
        }
      }
    });
  }

  void _onMeterChanged(TextEditingController controller, String value) {
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
    final formatted = digits.isEmpty ? '' : _formatCommas(int.parse(digits));
    if (formatted != value) {
      controller.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
    setState(() {});
  }

  Future<void> _saveReading() async {
    if (_saving) return;
    final targetRoomId = _roomId;
    if (targetRoomId.isEmpty) {
      showBillangNotice(context, 'No active room found.');
      return;
    }

    if (_startMeterController.text.trim().isEmpty ||
        _endMeterController.text.trim().isEmpty) {
      showBillangNotice(context, 'Enter both start and end meter readings.');
      return;
    }

    final start = _parseWhole(_startMeterController.text);
    final end = _parseWhole(_endMeterController.text);
    final rate = _parseDecimal(_rateController.text);

    if (end < start && !_meterReset) {
      showBillangNotice(
        context,
        'End reading is lower than start reading. Tick "Meter was reset" if it rolled over.',
      );
      return;
    }
    if (rate <= 0) {
      showBillangNotice(context, 'Enter a valid rate per kWh.');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _saving = true);

    try {
      await widget.client.rpc<dynamic>(
        'save_kuryente_reading',
        params: {
          'target_room': targetRoomId,
          'p_start_date': _startDate.toIso8601String().split('T').first,
          'p_end_date': _endDate.toIso8601String().split('T').first,
          'p_start_kwh': start,
          'p_end_kwh': end,
          'p_kwh_used': _kwhUsed,
          'p_rate_per_kwh': rate,
          'p_rate_source': _rateSourceController.text.trim(),
          'p_meter_reset': _meterReset,
        },
      );

      await _fetchKuryenteData(prefillForm: false);
      if (!mounted) return;
      setState(() => _showPerDayScreen = true);
      showBillangNotice(context, 'Reading saved.');
    } on PostgrestException catch (e) {
      if (mounted) showBillangNotice(context, e.message);
    } catch (_) {
      if (mounted) {
        showBillangNotice(context, 'Could not save reading. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_showPerDayScreen) {
      return KwhPerDayScreen(
        readings: _readings,
        loading: _loading,
        onRefresh: () => _fetchKuryenteData(prefillForm: false),
        onBack: () => setState(() => _showPerDayScreen = false),
      );
    }

    return RefreshIndicator(
      color: BillangColors.teal,
      onRefresh: () => _fetchKuryenteData(prefillForm: false),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Kuryente',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.6,
                        height: 1.1,
                        color: BillangColors.ink,
                        fontFamily: 'Baloo 2',
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Estimate your bill before it arrives',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: BillangColors.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => setState(() => _showPerDayScreen = true),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: BillangColors.mint,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: BillangColors.teal,
                      width: 1.5,
                    ),
                  ),
                  child: const Text(
                    'Estimate',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: BillangColors.teal,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          BillangButton(
            label: 'Savings planner',
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(builder: (_) => const TipidScreen()),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _ReadingCard(
                  heading: 'Start reading',
                  dateText: _formatPickerDate(_startDate),
                  onTapDate: () => _pickDate(isStart: true),
                  controller: _startMeterController,
                  focusNode: _startMeterFocus,
                  hintText: '0',
                  onChanged: (v) => _onMeterChanged(_startMeterController, v),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _ReadingCard(
                  heading: 'End reading',
                  dateText: _formatPickerDate(_endDate),
                  onTapDate: () => _pickDate(isStart: false),
                  controller: _endMeterController,
                  focusNode: _endMeterFocus,
                  hintText: '0',
                  onChanged: (v) => _onMeterChanged(_endMeterController, v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Rate (₱ per kWh)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: BillangColors.ink,
                      ),
                    ),
                    const SizedBox(height: 7),
                    _StyledInputBox(
                      focused: _rateFocus.hasFocus,
                      child: TextField(
                        controller: _rateController,
                        focusNode: _rateFocus,
                        onChanged: (_) => setState(() {}),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: BillangColors.ink,
                        ),
                        decoration: InputDecoration(
                          hintText: '0.00',
                          hintStyle: TextStyle(
                            color: BillangColors.muted.withValues(alpha: 0.45),
                            fontWeight: FontWeight.w800,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          isDense: true,
                          filled: false,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 13,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Rate source',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: BillangColors.ink,
                      ),
                    ),
                    const SizedBox(height: 7),
                    _StyledInputBox(
                      focused: _rateSourceFocus.hasFocus,
                      child: TextField(
                        controller: _rateSourceController,
                        focusNode: _rateSourceFocus,
                        textCapitalization: TextCapitalization.sentences,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: BillangColors.ink,
                        ),
                        decoration: InputDecoration(
                          hintText: "e.g. Landlord's bill",
                          hintStyle: TextStyle(
                            color: BillangColors.muted.withValues(alpha: 0.55),
                            fontWeight: FontWeight.w500,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          isDense: true,
                          filled: false,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _meterReset = !_meterReset),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    margin: const EdgeInsets.only(top: 1),
                    decoration: BoxDecoration(
                      color: _meterReset
                          ? BillangColors.teal
                          : BillangColors.paper,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(
                        color: _meterReset
                            ? BillangColors.ink
                            : BillangColors.ink.withValues(alpha: 0.65),
                        width: 1.6,
                      ),
                    ),
                    child: _meterReset
                        ? const Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: Colors.white,
                          )
                        : null,
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: 'Meter was reset. ',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: BillangColors.ink,
                              height: 1.35,
                            ),
                          ),
                          TextSpan(
                            text:
                                'Tick this only if the new reading is lower than the old one.',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: BillangColors.muted,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            decoration: BoxDecoration(
              color: BillangColors.teal,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: BillangColors.ink, width: 2.2),
              boxShadow: const [
                BoxShadow(
                  color: BillangColors.ink,
                  offset: Offset(0, 4),
                  blurRadius: 0,
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'You used',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        '${_formatCommas(_kwhUsed)} kWh in $_daysCount ${_daysCount == 1 ? 'day' : 'days'}',
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  height: 1.2,
                  color: Colors.white.withValues(alpha: 0.35),
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Estimated bill',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.92),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              _formatMoney(_estimatedTotal),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 28,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.6,
                                height: 1.15,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'Your share ÷ $_memberCount',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.92),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _formatMoney(_shareAmount),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 21,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.4,
                            height: 1.15,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  "This is an estimate. Your landlord's actual bill may differ.",
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.92),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              boxShadow: const [
                BoxShadow(
                  color: BillangColors.ink,
                  offset: Offset(0, 4),
                  blurRadius: 0,
                ),
              ],
            ),
            child: SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton(
                onPressed: _saving ? null : _saveReading,
                style: FilledButton.styleFrom(
                  backgroundColor: BillangColors.teal,
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: BillangColors.ink, width: 2.2),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                child: Text(_saving ? 'Saving…' : 'Save reading'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReadingCard extends StatelessWidget {
  const _ReadingCard({
    required this.heading,
    required this.dateText,
    required this.onTapDate,
    required this.controller,
    required this.focusNode,
    required this.hintText,
    required this.onChanged,
  });

  final String heading;
  final String dateText;
  final VoidCallback onTapDate;
  final TextEditingController controller;
  final FocusNode focusNode;
  final String hintText;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return BillangCard(
      padding: const EdgeInsets.all(14),
      borderRadius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            heading,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: BillangColors.muted,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Date',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: BillangColors.ink,
            ),
          ),
          const SizedBox(height: 6),
          InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: onTapDate,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                color: BillangColors.paper,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: BillangColors.ink.withValues(alpha: 0.55),
                  width: 1.3,
                ),
              ),
              child: Text(
                dateText,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: BillangColors.ink,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Meter (kWh)',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: BillangColors.ink,
            ),
          ),
          const SizedBox(height: 6),
          _StyledInputBox(
            focused: focusNode.hasFocus,
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              onChanged: onChanged,
              keyboardType: TextInputType.number,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: BillangColors.ink,
                letterSpacing: -0.3,
              ),
              decoration: InputDecoration(
                hintText: hintText,
                hintStyle: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: BillangColors.muted.withValues(alpha: 0.45),
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                isDense: true,
                filled: false,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StyledInputBox extends StatelessWidget {
  const _StyledInputBox({
    required this.focused,
    required this.child,
  });

  final bool focused;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: BillangColors.paper,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: focused
              ? BillangColors.teal
              : BillangColors.ink.withValues(alpha: 0.55),
          width: focused ? 2.2 : 1.3,
        ),
        boxShadow: focused
            ? const [
                BoxShadow(
                  color: BillangColors.mint,
                  spreadRadius: 2.5,
                  blurRadius: 0,
                ),
              ]
            : null,
      ),
      child: child,
    );
  }
}