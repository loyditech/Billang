import 'dart:convert';

import 'package:billang/tipid/tipid_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const response = '''{
  "status":"success", "achieved_kwh_reduction_per_day":"1.680000",
  "est_30d_peso_saved":"759.10", "total_inconvenience_cost":10,
  "adjustments":[{"appliance_id":"ac","change_minutes_per_day":-120},
                 {"appliance_id":"fan","change_minutes_per_day":120}]
}''';

void main() {
  test('sends decimal strings and parses signed usage changes', () async {
    final httpClient = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/bridge/api/v1/ai/plan-savings');
      expect(request.followRedirects, isFalse);
      expect(request.headers.containsKey('authorization'), isFalse);
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['data_origin'], 'synthetic');
      expect(body['target_source'], 'ds_budget');
      expect(body['target_kwh_reduction_per_day'], '1.467130');
      expect(body['rate_php_per_kwh'], '15.0615');
      expect(body['rate_basis'], 'published_benchmark');
      expect(body['substitution'], {'ac_id': 'ac', 'fan_id': 'fan'});
      expect((body['appliances'] as List).first, {
        'id': 'ac',
        'name': 'Window AC',
        'watts': 900,
        'current_minutes': 240,
        'min_minutes': 120,
        'max_minutes': 240,
        'step_minutes': 60,
        'inconvenience_weight': 5,
      });
      return http.Response(response, 200);
    });
    addTearDown(httpClient.close);
    final result = await TipidApi(
      httpClient,
      'https://example.test/bridge/',
    ).plan(TipidPlanRequest.sample);
    expect(result, isA<TipidPlanSuccess>());
    final plan = result as TipidPlanSuccess;
    expect(plan.estimatedSavings, '759.10');
    expect(plan.adjustments.map((a) => a.minutes), [-120, 120]);
  });

  test('distinguishes no solution from request failures', () async {
    final client = MockClient(
      (_) async => http.Response('''{
      "status":"no_solution", "max_achievable_kwh_reduction_per_day":"2.340000",
      "reason":"target_exceeds_exact_capacity"
    }''', 200),
    );
    addTearDown(client.close);
    final result = await TipidApi(
      client,
      'https://example.test',
    ).plan(TipidPlanRequest.sample);
    expect((result as TipidNoSolution).maxReduction, '2.340000');
  });

  test('rejects remote HTTP without sending data', () async {
    final client = MockClient((_) async => fail('Should not send request'));
    addTearDown(client.close);
    await expectLater(
      TipidApi(client, 'http://example.test').plan(TipidPlanRequest.sample),
      throwsA(isA<TipidApiException>()),
    );
  });

  test('maps validation errors without echoing raw API text', () async {
    final client = MockClient(
      (_) async => http.Response('''{
      "detail":[{"type":"problem_size_exceeds_demo_limit", "msg":"internal"}]
    }''', 422),
    );
    addTearDown(client.close);
    await expectLater(
      TipidApi(client, 'https://example.test').plan(TipidPlanRequest.sample),
      throwsA(
        isA<TipidApiException>().having(
          (e) => e.message,
          'message',
          contains('larger adjustment steps'),
        ),
      ),
    );
  });

  const liveUrl = String.fromEnvironment('BILLANG_AI_SMOKE_URL');
  test('matches upstream sample savings against the live API', () async {
    final client = http.Client();
    addTearDown(client.close);
    final result = await TipidApi(
      client,
      liveUrl,
    ).plan(TipidPlanRequest.sample) as TipidPlanSuccess;
    expect(result.achievedReduction, '1.680000');
    expect(result.estimatedSavings, '759.10');
    expect(result.inconvenienceCost, 10);
    expect(result.adjustments.map((a) => a.minutes), [-120, 120]);
  }, skip: liveUrl.isEmpty);
}
