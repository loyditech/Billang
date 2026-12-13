import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/billang_widgets.dart';
import '../../core/widgets/billie_artwork.dart';
import 'kuryente_insights_screen.dart';
import 'kuryente_models.dart';

class KwhPerDayScreen extends StatelessWidget {
  const KwhPerDayScreen({
    required this.readings,
    this.loading = false,
    this.onRefresh,
    this.onBack,
    super.key,
  });

  final List<KuryentePeriod> readings;
  final bool loading;
  final Future<void> Function()? onRefresh;
  final VoidCallback? onBack;

  List<KuryentePeriod> get _chartPeriods {
    if (readings.length <= 3) return readings;
    return readings.sublist(readings.length - 3);
  }

  String _rangeLabel(KuryentePeriod p) {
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
    return '${months[p.startDate.month - 1]} ${p.startDate.day} – '
        '${months[p.endDate.month - 1]} ${p.endDate.day}';
  }

  String _shortPeriodLabel(KuryentePeriod p) {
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
    return '${months[p.startDate.month - 1]} – ${months[p.endDate.month - 1]}';
  }

  int _percentDelta(List<KuryentePeriod> list) {
    if (list.length < 2) return 0;
    final prev = list[list.length - 2].perDay;
    final curr = list.last.perDay;
    if (prev <= 0) return 0;
    return (((curr - prev) / prev) * 100).round();
  }

  @override
  Widget build(BuildContext context) {
    final chartPeriods = _chartPeriods;
    final delta = _percentDelta(chartPeriods);
    final absDelta = delta.abs();
    final maxPerDay = chartPeriods.isEmpty
        ? 1.0
        : chartPeriods.map((p) => p.perDay).reduce(math.max).clamp(0.1, 9999.0);

    final String pillLabel = chartPeriods.length < 2
        ? 'First period'
        : delta > 0
        ? 'Up about $absDelta%'
        : delta < 0
        ? 'Down about $absDelta%'
        : 'About the same';

    final IconData pillIcon = chartPeriods.length < 2
        ? Icons.bolt_rounded
        : delta > 0
        ? Icons.trending_up_rounded
        : delta < 0
        ? Icons.trending_down_rounded
        : Icons.trending_flat_rounded;

    final String billieMessage = chartPeriods.isEmpty
        ? 'Save your first meter reading so I can compare your daily kWh across billing periods.'
        : chartPeriods.length == 1
        ? 'Your room averaged ${chartPeriods.last.perDay.toStringAsFixed(2)} kWh per day this period. Save your next reading to compare trends.'
        : delta > 0
        ? "Your room used about $absDelta% more per day than last period. That's a signal, not proof of waste."
        : delta < 0
        ? 'Your room used about $absDelta% less per day than last period. Nice and steady.'
        : 'Your room used about the same kWh per day as last period.';

    final listView = ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: onBack ?? () => Navigator.of(context).maybePop(),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(
                    Icons.arrow_back_rounded,
                    size: 24,
                    color: BillangColors.ink,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'kWh per day',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.5,
                      height: 1.1,
                      color: BillangColors.ink,
                      fontFamily: 'Baloo 2',
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Fair across periods of different length',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: BillangColors.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (!loading && readings.isNotEmpty) ...[
          BillangButton(
            label: 'Electricity insights',
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => KuryenteInsightsScreen(
                  readings: List.unmodifiable(readings),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (loading && readings.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(
              child: CircularProgressIndicator(color: BillangColors.teal),
            ),
          )
        else if (readings.isEmpty) ...[
          BillangCard(
            color: BillangColors.paper,
            borderRadius: 22,
            padding: const EdgeInsets.all(20),
            child: const Text(
              'No saved readings yet. Enter your start and end meter readings and tap "Save reading" to track daily usage.',
              style: TextStyle(
                color: BillangColors.muted,
                fontSize: 13.5,
                height: 1.45,
              ),
            ),
          ),
          const SizedBox(height: 16),
          _BillieExplainsCard(message: billieMessage),
        ] else ...[
          BillangCard(
            color: BillangColors.paper,
            borderRadius: 22,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        'Daily use by billing period',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900,
                          color: BillangColors.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(
                      label: pillLabel,
                      icon: pillIcon,
                      backgroundColor: BillangColors.goldSoft,
                      foregroundColor: const Color(0xFF7A5600),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                SizedBox(
                  height: 170,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < chartPeriods.length; i++) ...[
                        if (i > 0) const SizedBox(width: 18),
                        Expanded(
                          child: _UsageBarColumn(
                            valueText: chartPeriods[i].perDay.toStringAsFixed(
                              2,
                            ),
                            fraction: (chartPeriods[i].perDay / maxPerDay)
                                .clamp(0.25, 1.0),
                            isLatest: i == chartPeriods.length - 1,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Container(
                  height: 1.2,
                  color: BillangColors.muted.withValues(alpha: 0.45),
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < chartPeriods.length; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              _rangeLabel(chartPeriods[i]),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: i == chartPeriods.length - 1
                                    ? FontWeight.w900
                                    : FontWeight.w600,
                                color: i == chartPeriods.length - 1
                                    ? BillangColors.ink
                                    : BillangColors.muted,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${chartPeriods[i].days} ${chartPeriods[i].days == 1 ? 'day' : 'days'}',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: i == chartPeriods.length - 1
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: i == chartPeriods.length - 1
                                    ? BillangColors.ink
                                    : BillangColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _BillieExplainsCard(message: billieMessage),
          const SizedBox(height: 16),
          BillangCard(
            color: BillangColors.paper,
            borderRadius: 22,
            padding: EdgeInsets.zero,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Column(
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(18, 14, 18, 12),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 5,
                          child: Text(
                            'Period',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: BillangColors.ink,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            'kWh',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: BillangColors.ink,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 3,
                          child: Text(
                            'Per day',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: BillangColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (var i = 0; i < readings.length; i++) ...[
                    Container(height: 1, color: BillangColors.borderSoft),
                    Container(
                      color: i == readings.length - 1
                          ? BillangColors.mint.withValues(alpha: 0.65)
                          : BillangColors.paper,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 5,
                            child: Text(
                              _shortPeriodLabel(readings[i]),
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: i == readings.length - 1
                                    ? FontWeight.w900
                                    : FontWeight.w600,
                                color: BillangColors.ink,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              '${readings[i].kwhUsed}',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: i == readings.length - 1
                                    ? FontWeight.w900
                                    : FontWeight.w600,
                                color: BillangColors.ink,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Text(
                              readings[i].perDay.toStringAsFixed(2),
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: i == readings.length - 1
                                    ? FontWeight.w900
                                    : FontWeight.w800,
                                color: BillangColors.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );

    if (onRefresh == null) return listView;
    return RefreshIndicator(
      color: BillangColors.teal,
      onRefresh: onRefresh!,
      child: listView,
    );
  }
}

class _BillieExplainsCard extends StatelessWidget {
  const _BillieExplainsCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return BillangCard(
      color: BillangColors.goldSoft,
      boldBorder: true,
      raised: true,
      padding: const EdgeInsets.fromLTRB(8, 14, 14, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          const SizedBox(
            width: 104,
            height: 138,
            child: BillieArtwork(
              pose: BilliePose.wave,
              transparentBackground: true,
            ),
          ),
          const SizedBox(width: 2),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _BillieSpeechBubble(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'BILLIE EXPLAINS',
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
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UsageBarColumn extends StatelessWidget {
  const _UsageBarColumn({
    required this.valueText,
    required this.fraction,
    required this.isLatest,
  });

  final String valueText;
  final double fraction;
  final bool isLatest;

  @override
  Widget build(BuildContext context) {
    const maxBarHeight = 136.0;
    final barHeight = maxBarHeight * fraction;

    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text(
          valueText,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w900,
            color: BillangColors.ink,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          height: barHeight,
          decoration: BoxDecoration(
            color: isLatest ? BillangColors.teal : BillangColors.mint,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
            border: Border(
              top: BorderSide(
                color: isLatest ? BillangColors.ink : BillangColors.teal,
                width: isLatest ? 2.0 : 1.8,
              ),
              left: BorderSide(
                color: isLatest ? BillangColors.ink : BillangColors.teal,
                width: isLatest ? 2.0 : 1.8,
              ),
              right: BorderSide(
                color: isLatest ? BillangColors.ink : BillangColors.teal,
                width: isLatest ? 2.0 : 1.8,
              ),
            ),
          ),
        ),
      ],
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
    const top = 0.0;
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
