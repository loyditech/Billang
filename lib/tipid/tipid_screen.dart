import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import '../core/widgets/billang_widgets.dart';
import 'tipid_api.dart';

class TipidScreen extends StatefulWidget {
  const TipidScreen({
    this.apiUrl = TipidApi.configuredUrl,
    this.createClient = http.Client.new,
    super.key,
  });

  final String apiUrl;
  final http.Client Function() createClient;

  @override
  State<TipidScreen> createState() => _TipidScreenState();
}

class _TipidScreenState extends State<TipidScreen> {
  final _form = GlobalKey<FormState>();
  final _target = TextEditingController();
  final _rate = TextEditingController();
  final _reference = TextEditingController();
  final _appliances = <TipidAppliance>[];
  late final _client = widget.createClient();
  var _rateBasis = TipidRateBasis.landlordFlatRate;
  (String, String)? _pair;
  int _nextId = 0;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _target.dispose();
    _rate.dispose();
    _reference.dispose();
    _client.close();
    super.dispose();
  }

  Future<void> _edit([TipidAppliance? appliance]) async {
    final edited = await showDialog<TipidAppliance>(
      context: context,
      builder: (_) => _ApplianceDialog(
        id: appliance?.id ?? 'appliance-${++_nextId}',
        existing: appliance,
      ),
    );
    if (edited == null || !mounted) return;
    setState(() {
      if (appliance == null) {
        _appliances.add(edited);
      } else {
        _appliances[_appliances.indexOf(appliance)] = edited;
        _pair = null;
      }
      _error = null;
    });
  }

  Future<void> _plan([TipidPlanRequest? sample]) async {
    if (_busy) return;
    if (sample == null && !_form.currentState!.validate()) return;
    if (sample == null && _appliances.isEmpty) {
      setState(() => _error = 'Add at least one appliance first.');
      return;
    }
    final input =
        sample ??
        TipidPlanRequest(
          target: _target.text.trim(),
          rate: _rate.text.trim(),
          rateBasis: _rateBasis,
          rateReference: _reference.text.trim(),
          appliances: List.unmodifiable(_appliances),
          substitution: _pair,
        );
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await TipidApi(_client, widget.apiUrl).plan(input);
      if (!mounted) return;
      setState(() => _busy = false);
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => _PlanPage(input: input, result: result),
        ),
      );
    } on TipidApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final configured = widget.apiUrl.trim().isNotEmpty;
    final pairs = [
      for (final ac in _appliances)
        for (final fan in _appliances)
          if (ac.watts > fan.watts &&
              ac.current - ac.minimum >= ac.step &&
              fan.maximum - fan.current >= ac.step)
            (ac, fan),
    ];
    return Scaffold(
      backgroundColor: BillangColors.cream,
      appBar: AppBar(
        title: const Text(
          'Savings planner',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
      body: Form(
        key: _form,
        child: _PageList(
          children: [
            BillangCard(
              color: BillangColors.goldSoft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.bolt_rounded,
                    color: BillangColors.teal,
                    size: 28,
                  ),
                  const Text(
                    'Tipid-Kuryente',
                    style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Find appliance adjustments that meet your daily electricity savings goal with the least disruption.',
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: !configured || _busy
                        ? null
                        : () => _plan(TipidPlanRequest.sample),
                    child: const Text('Try sample plan'),
                  ),
                  if (!configured)
                    const Text('Planning service is not configured.'),
                  if (_busy) const LinearProgressIndicator(),
                  if (_error case final error?)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Semantics(liveRegion: true, child: Text(error)),
                    ),
                ],
              ),
            ),
            BillangCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _Heading('1. Set your goal'),
                  _field(
                    _target,
                    'Daily reduction target (kWh)',
                    enabled: !_busy,
                    decimal: true,
                    validator: (value) =>
                        !TipidPlanRequest.targetPattern.hasMatch(value ?? '') ||
                            (value?.length ?? 0) > 24
                        ? 'Enter a nonnegative decimal with up to 6 decimal places.'
                        : null,
                  ),
                  _field(
                    _rate,
                    'Rate (₱ per kWh)',
                    enabled: !_busy,
                    decimal: true,
                    validator: (value) =>
                        !TipidPlanRequest.ratePattern.hasMatch(value ?? '') ||
                            (value?.length ?? 0) > 24 ||
                            (double.tryParse(value ?? '') ?? 0) <= 0
                        ? 'Enter a positive rate.'
                        : null,
                  ),
                  DropdownMenu<TipidRateBasis>(
                    initialSelection: _rateBasis,
                    expandedInsets: EdgeInsets.zero,
                    enabled: !_busy,
                    label: const Text('Rate basis'),
                    dropdownMenuEntries: const [
                      DropdownMenuEntry(
                        value: TipidRateBasis.landlordFlatRate,
                        label: 'Landlord flat rate',
                      ),
                      DropdownMenuEntry(
                        value: TipidRateBasis.billStatedRate,
                        label: 'Rate shown on bill',
                      ),
                      DropdownMenuEntry(
                        value: TipidRateBasis.publishedBenchmark,
                        label: 'Published benchmark',
                      ),
                    ],
                    onSelected: (value) {
                      if (value != null) _rateBasis = value;
                    },
                  ),
                  _field(_reference, 'Rate reference', enabled: !_busy),
                ],
              ),
            ),
            BillangCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _Heading('2. Add appliances'),
                  if (_appliances.isEmpty)
                    const Text(
                      'Add the appliances whose usage you can adjust.',
                    ),
                  for (final a in _appliances)
                    Row(
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Text(
                              '${a.name}\n${a.watts} W · ${a.current} min/day',
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Edit ${a.name}',
                          onPressed: _busy ? null : () => _edit(a),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                        IconButton(
                          tooltip: 'Remove ${a.name}',
                          onPressed: _busy
                              ? null
                              : () => setState(() {
                                  _appliances.remove(a);
                                  _pair = null;
                                }),
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    ),
                  TextButton.icon(
                    onPressed: _busy || _appliances.length >= 8
                        ? null
                        : () => _edit(),
                    icon: const Icon(Icons.add),
                    label: Text(
                      _appliances.length >= 8
                          ? '8 appliances maximum'
                          : 'Add appliance',
                    ),
                  ),
                  if (pairs.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    DropdownButtonFormField<(String, String)>(
                      key: ValueKey((
                        _pair,
                        pairs.map((p) => '${p.$1.id}:${p.$2.id}').join(','),
                      )),
                      initialValue: _pair,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Optional AC → fan swap',
                      ),
                      items: [
                        const DropdownMenuItem(child: Text('No swap')),
                        for (final (ac, fan) in pairs)
                          DropdownMenuItem(
                            value: (ac.id, fan.id),
                            child: Text(
                              '${ac.name} → ${fan.name}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _busy
                          ? null
                          : (pair) => setState(() => _pair = pair),
                    ),
                  ],
                ],
              ),
            ),
            const Text(
              'Planning sends your goal, rate, and appliance settings to the analytics service. No account or room details are sent.',
            ),
            BillangButton(
              onPressed: !configured || _busy ? null : () => _plan(),
              label: 'Build savings plan',
            ),
            if (_error case final error?)
              Semantics(liveRegion: true, child: Text(error)),
          ],
        ),
      ),
    );
  }
}

class _ApplianceDialog extends StatefulWidget {
  const _ApplianceDialog({required this.id, this.existing});
  final String id;
  final TipidAppliance? existing;

  @override
  State<_ApplianceDialog> createState() => _ApplianceDialogState();
}

class _ApplianceDialogState extends State<_ApplianceDialog> {
  final _form = GlobalKey<FormState>();
  late final _fields = [
    for (final value in [
      widget.existing?.name,
      widget.existing?.watts,
      widget.existing?.current,
      widget.existing?.minimum ?? 0,
      widget.existing?.maximum,
      widget.existing?.step ?? 30,
      widget.existing?.weight ?? 1,
    ])
      TextEditingController(text: value?.toString() ?? ''),
  ];
  static const _labels = [
    'Appliance name',
    'Power (W)',
    'Current minutes/day',
    'Minimum minutes/day',
    'Maximum minutes/day',
    'Adjustment step (min)',
    'Inconvenience per step',
  ];

  @override
  void dispose() {
    for (final field in _fields) {
      field.dispose();
    }
    super.dispose();
  }

  int? _number(int i) => int.tryParse(_fields[i].text.trim());

  String? _validate(int i, String? value) {
    if (i == 0) return (value ?? '').isEmpty ? 'Enter a name.' : null;
    final number = int.tryParse(value ?? '');
    final min = i >= 2 && i <= 4 ? 0 : 1;
    final max = i >= 2 && i <= 5 ? 1440 : 1000000;
    if (number == null || number < min || number > max) {
      return 'Enter a whole number from $min to $max.';
    }
    if (i == 2 && (_number(3) ?? 0) > number) {
      return 'Current time must be at least the minimum.';
    }
    if (i == 4 && (_number(2) ?? 0) > number) {
      return 'Maximum time must be at least the current time.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.existing == null ? 'Add appliance' : 'Edit appliance'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < _labels.length; i++)
            _field(
              _fields[i],
              _labels[i],
              integer: i != 0,
              validator: (value) => _validate(i, value),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          Navigator.pop(
            context,
            TipidAppliance(
              widget.id,
              _fields[0].text.trim(),
              _number(1)!,
              _number(2)!,
              _number(3)!,
              _number(4)!,
              _number(5)!,
              _number(6)!,
            ),
          );
        },
        child: const Text('Save appliance'),
      ),
    ],
  );
}

Widget _field(
  TextEditingController controller,
  String label, {
  bool enabled = true,
  bool integer = false,
  bool decimal = false,
  String? Function(String?)? validator,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 12, top: 6),
  child: TextFormField(
    controller: controller,
    enabled: enabled,
    maxLength: integer || decimal ? 24 : 120,
    keyboardType: integer || decimal
        ? TextInputType.numberWithOptions(decimal: decimal)
        : TextInputType.text,
    decoration: InputDecoration(labelText: label, counterText: ''),
    validator: (value) => (validator ?? _required)(value?.trim()),
  ),
);

String? _required(String? value) => (value ?? '').isEmpty ? 'Required.' : null;

class _PlanPage extends StatelessWidget {
  const _PlanPage({required this.input, required this.result});
  final TipidPlanRequest input;
  final TipidPlanResult result;

  @override
  Widget build(BuildContext context) {
    final plan = result;
    final names = {for (final item in input.appliances) item.id: item.name};
    return Scaffold(
      backgroundColor: BillangColors.cream,
      appBar: AppBar(
        title: Text(
          input.synthetic ? 'Sample savings plan' : 'Your savings plan',
        ),
      ),
      body: _PageList(
        children: [
          if (input.synthetic)
            const BillangCard(
              color: BillangColors.goldSoft,
              child: Text(
                'Example only · synthetic appliance data and a sample benchmark rate.',
              ),
            ),
          if (plan is TipidPlanSuccess) ...[
            BillangCard(
              color: BillangColors.mint,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _Heading('Estimated savings over 30 days'),
                  Text(
                    '₱${plan.estimatedSavings}',
                    style: const TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    '${plan.achievedReduction} kWh less per day · target ${input.target} kWh/day',
                  ),
                  Text(
                    'Based on ₱${input.rate}/kWh. This is not your actual bill.',
                  ),
                ],
              ),
            ),
            BillangCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _Heading('Daily adjustments'),
                  if (plan.adjustments.isEmpty)
                    const Text('No changes needed.'),
                  for (final adjustment in plan.adjustments)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        '${names[adjustment.applianceId] ?? 'Appliance'}: ${adjustment.minutes.abs()} min ${adjustment.minutes < 0 ? 'less' : 'more'} per day',
                      ),
                    ),
                ],
              ),
            ),
          ] else if (plan is TipidNoSolution)
            BillangCard(
              color: BillangColors.goldSoft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _Heading('No plan meets this goal'),
                  Text(
                    'Your goal is ${input.target} kWh/day. With these limits the maximum is ${plan.maxReduction} kWh/day.',
                  ),
                  const Text(
                    'Try a lower target or adjust the appliance limits.',
                  ),
                ],
              ),
            ),
          OutlinedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Back to planner'),
          ),
        ],
      ),
    );
  }
}

class _PageList extends StatelessWidget {
  const _PageList({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          // Keep every field mounted so submit validates fields above the fold.
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final child in children)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: child,
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
    ),
  );
}
