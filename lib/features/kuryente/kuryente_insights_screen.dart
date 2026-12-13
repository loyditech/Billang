import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/billang_widgets.dart';
import 'kuryente_api.dart';
import 'kuryente_models.dart';

class KuryenteInsightsScreen extends StatefulWidget {
  const KuryenteInsightsScreen({
    required this.readings,
    this.baseUrl = KuryenteApi.configuredUrl,
    this.createClient = http.Client.new,
    super.key,
  });

  final List<KuryentePeriod> readings;
  final String baseUrl;
  final http.Client Function() createClient;

  @override
  State<KuryenteInsightsScreen> createState() => _KuryenteInsightsScreenState();
}

class _KuryenteInsightsScreenState extends State<KuryenteInsightsScreen> {
  late final http.Client _client = widget.createClient();
  late final KuryenteApi _api = KuryenteApi(_client, widget.baseUrl);
  late final _periods = KuryenteApi.selectPeriods(widget.readings);
  bool _busy = false;
  bool _useBenchmark = false;
  String? _error;
  KuryenteAnalysis? _analysis;
  KuryenteBenchmark? _benchmark;

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }

  Future<void> _analyze() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _analysis = null;
      _benchmark = null;
    });
    try {
      final benchmark = _useBenchmark ? await _api.benchmark() : null;
      if (!mounted) return;
      final analysis = await _api.analyze(_periods, benchmark: benchmark);
      if (!mounted) return;
      setState(() {
        _analysis = analysis;
        _benchmark = benchmark;
      });
    } on KuryenteApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final analysis = _analysis;
    final benchmark = _benchmark;
    final change = analysis?.dailyChangePercent;
    final configured = widget.baseUrl.trim().isNotEmpty;
    return Scaffold(
      backgroundColor: BillangColors.cream,
      appBar: AppBar(
        backgroundColor: BillangColors.cream,
        foregroundColor: BillangColors.ink,
        title: const Text('Electricity insights', style: _heading),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            BillangCard(
              color: BillangColors.mint,
              boldBorder: true,
              raised: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Compare daily usage', style: _heading),
                  const SizedBox(height: 6),
                  Text(
                    !configured
                        ? 'Online insights are not configured. Your saved readings are still available.'
                        : widget.readings.isEmpty
                        ? 'Save a meter reading to see insights.'
                        : _periods.isEmpty
                        ? 'The latest period needs separate start and end dates and uninterrupted meter readings. Reset periods remain in your history.'
                        : _periods.length == 1
                        ? 'Only the latest period can be analyzed. A comparison needs two compatible periods.'
                        : 'Compare your two latest periods, even when their billing cycles have different lengths.',
                  ),
                ],
              ),
            ),
            if (configured && _periods.isNotEmpty) ...[
              const SizedBox(height: 16),
              BillangCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Material(
                      type: MaterialType.transparency,
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Include a benchmark estimate'),
                        subtitle: const Text(
                          'Use the published Meralco rate, not your actual bill.',
                        ),
                        value: _useBenchmark,
                        onChanged: _busy
                            ? null
                            : (value) => setState(() {
                                _useBenchmark = value;
                                _analysis = null;
                                _benchmark = null;
                                _error = null;
                              }),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Analyze sends the selected dates and meter readings to the analytics service without room or account details.',
                      style: TextStyle(color: BillangColors.muted),
                    ),
                    const SizedBox(height: 12),
                    BillangButton(
                      label: _busy
                          ? 'Analyzing…'
                          : _error != null
                          ? 'Try again'
                          : 'Analyze readings',
                      onPressed: _busy ? null : _analyze,
                    ),
                    if (_busy) ...[
                      const SizedBox(height: 12),
                      const LinearProgressIndicator(color: BillangColors.teal),
                    ],
                    if (_error case final error?) ...[
                      const SizedBox(height: 12),
                      Semantics(liveRegion: true, child: Text(error)),
                    ],
                  ],
                ),
              ),
            ],
            if (analysis != null) ...[
              const SizedBox(height: 16),
              BillangCard(
                color: BillangColors.goldSoft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Latest billing period', style: _heading),
                    const SizedBox(height: 8),
                    Text('${analysis.dailyKwh} kWh per day'),
                    Text('${analysis.totalKwh} kWh over ${analysis.days} days'),
                    Text('${analysis.normalizedKwh} kWh at 30 days'),
                    if (analysis.hasComparison) ...[
                      const SizedBox(height: 8),
                      Text(
                        change == null
                            ? 'No percentage change: earlier usage was zero.'
                            : '${change.startsWith('-') ? '' : '+'}$change% daily usage vs. prior period',
                      ),
                    ],
                    if (benchmark != null &&
                        analysis.estimated30DayCost != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        '₱${analysis.estimated30DayCost} estimated over 30 days',
                        style: _heading,
                      ),
                      Text(
                        'Meralco 200 kWh non-lifeline benchmark (${benchmark.month}): ₱${benchmark.rate}/kWh. Not your actual bill.',
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

const _heading = TextStyle(
  fontSize: 18,
  color: BillangColors.ink,
  fontWeight: FontWeight.w900,
);
