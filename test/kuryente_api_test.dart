import 'dart:convert';

import 'package:billang/features/kuryente/kuryente_api.dart';
import 'package:billang/features/kuryente/kuryente_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

KuryentePeriod period(
  int startDay,
  int endDay,
  int start,
  int end, {
  bool reset = false,
}) => KuryentePeriod(
  id: 'private-database-id',
  startDate: DateTime(2026, 1, startDay),
  endDate: DateTime(2026, 1, endDay),
  startKwh: start,
  endKwh: end,
  kwhUsed: end >= start ? end - start : 0,
  ratePerKwh: 15,
  rateSource: 'private landlord name',
  meterReset: reset,
);

const analysisJson = '''{
  "latest_period": {
    "billing_days": 10, "total_kwh": "70.00", "kwh_per_day": "7.0000",
    "normalized_30d_kwh": "210.00", "estimated_30d_cost_php": null
  },
  "comparison": {"kwh_per_day_pct_change": "16.67"}
}''';

void main() {
  final previous = period(1, 11, 0, 60);
  final latest = period(11, 21, 60, 130);

  test('serializes compatible periods without Supabase data', () async {
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/proxy/api/v1/ds/analyze-consumption');
      expect(request.followRedirects, isFalse);
      expect(request.headers.containsKey('authorization'), isFalse);
      expect(jsonDecode(request.body), {
        'data_origin': 'app_input',
        'periods': [
          {
            'period_id': 'period-1',
            'start_date': '2026-01-01',
            'end_date': '2026-01-11',
            'start_reading_kwh': '0',
            'end_reading_kwh': '60',
          },
          {
            'period_id': 'period-2',
            'start_date': '2026-01-11',
            'end_date': '2026-01-21',
            'start_reading_kwh': '60',
            'end_reading_kwh': '130',
          },
        ],
      });
      return http.Response(analysisJson, 200);
    });
    addTearDown(client.close);
    final result = await KuryenteApi(
      client,
      'https://example.test/proxy/',
    ).analyze([latest, previous, period(1, 2, 0, 1)]);
    expect(result.dailyKwh, '7.0000');
    expect(result.dailyChangePercent, '16.67');
    expect(result.estimated30DayCost, isNull);
  });

  test('attaches published provenance to the latest period only', () async {
    final client = MockClient((request) async {
      if (request.method == 'GET') {
        expect(request.url.path, '/api/v1/ds/rates');
        return http.Response('''{
          "latest_billing_month":"2026-11", "latest_rate_php_per_kwh":"15.5510",
          "rate_reference":"meralco_200kwh_non_lifeline"
        }''', 200);
      }
      final periods = jsonDecode(request.body)['periods'] as List<dynamic>;
      expect(periods.first['rate_basis'], isNull);
      expect(periods.last['rate_basis'], 'published_benchmark');
      expect(periods.last['rate_php_per_kwh'], '15.5510');
      expect(periods.last['rate_reference'], 'meralco_200kwh_non_lifeline');
      return http.Response(analysisJson.replaceFirst('null', '"3265.71"'), 200);
    });
    addTearDown(client.close);
    final api = KuryenteApi(client, 'https://example.test');
    final benchmark = await api.benchmark();
    expect(benchmark.month, '2026-11');
    expect(
      (await api.analyze([
        previous,
        latest,
      ], benchmark: benchmark)).estimated30DayCost,
      '3265.71',
    );
  });

  test('excludes reset, overlapping and mismatched boundary periods', () {
    expect(KuryenteApi.selectPeriods([period(1, 12, 0, 65), latest]), [latest]);
    expect(KuryenteApi.selectPeriods([period(1, 11, 0, 59), latest]), [latest]);
    expect(
      KuryenteApi.selectPeriods([previous, period(11, 21, 60, 2, reset: true)]),
      isEmpty,
    );
    expect(
      KuryenteApi.selectPeriods([previous, period(21, 21, 60, 61)]),
      isEmpty,
    );
  });

  test('handles validation, outages, malformed data and redirects', () async {
    for (final status in [302, 422, 500, 200]) {
      final client = MockClient(
        (_) async => http.Response('invalid body', status),
      );
      addTearDown(client.close);
      final api = KuryenteApi(client, 'https://example.test');
      await expectLater(
        api.analyze([latest]),
        throwsA(isA<KuryenteApiException>()),
      );
    }
  });

  test('rejects an unconfigured URL and insecure remote hosts', () async {
    final client = MockClient(
      (_) async => throw StateError('Unexpected request'),
    );
    addTearDown(client.close);
    for (final url in ['', 'http://example.test']) {
      await expectLater(
        KuryenteApi(client, url).analyze([latest]),
        throwsA(isA<KuryenteApiException>()),
      );
    }
  });

  const liveUrl = String.fromEnvironment('BILLANG_DS_SMOKE_URL');
  test(
    'matches the upstream two-period fixture against a live service',
    () async {
      final client = http.Client();
      addTearDown(client.close);
      final api = KuryenteApi(client, liveUrl);
      final benchmark = await api.benchmark();
      expect(benchmark.reference, 'meralco_200kwh_non_lifeline');
      final analyzed = await api.analyze([
        KuryentePeriod.fromMap({
          'start_date': '2026-08-29',
          'end_date': '2026-09-28',
          'start_kwh': 1410,
          'end_kwh': 1605,
        }),
        KuryentePeriod.fromMap({
          'start_date': '2026-09-28',
          'end_date': '2026-10-31',
          'start_kwh': 1605,
          'end_kwh': 1836,
        }),
      ], benchmark: benchmark);
      expect(analyzed.dailyKwh, '7.0000');
      expect(analyzed.normalizedKwh, '210.00');
      expect(analyzed.dailyChangePercent, '7.69');
      expect(analyzed.estimated30DayCost, isNotNull);
    },
    skip: liveUrl.isEmpty,
  );
}
