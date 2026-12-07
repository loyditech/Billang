class KuryentePeriod {
  const KuryentePeriod({
    required this.startDate,
    required this.endDate,
    required this.startKwh,
    required this.endKwh,
    required this.kwhUsed,
    required this.ratePerKwh,
    required this.rateSource,
    this.id,
    this.meterReset = false,
  });

  final String? id;
  final DateTime startDate;
  final DateTime endDate;
  final int startKwh;
  final int endKwh;
  final int kwhUsed;
  final double ratePerKwh;
  final String rateSource;
  final bool meterReset;

  factory KuryentePeriod.fromMap(Map<String, dynamic> map) {
    final start = DateTime.parse(map['start_date'].toString());
    final end = DateTime.parse(map['end_date'].toString());
    final sKwh = (map['start_kwh'] as num?)?.toInt() ?? 0;
    final eKwh = (map['end_kwh'] as num?)?.toInt() ?? 0;
    final used = (map['kwh_used'] as num?)?.toInt() ??
        (eKwh >= sKwh ? eKwh - sKwh : 0);

    return KuryentePeriod(
      id: map['id']?.toString(),
      startDate: start,
      endDate: end,
      startKwh: sKwh,
      endKwh: eKwh,
      kwhUsed: used,
      ratePerKwh: (map['rate_per_kwh'] as num?)?.toDouble() ?? 0,
      rateSource: (map['rate_source'] ?? '').toString(),
      meterReset: (map['meter_reset'] as bool?) ?? false,
    );
  }

  int get days {
    final diff = DateTime(endDate.year, endDate.month, endDate.day)
        .difference(DateTime(startDate.year, startDate.month, startDate.day))
        .inDays;
    return diff < 1 ? 1 : diff;
  }

  double get perDay => kwhUsed / days;
}