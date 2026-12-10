import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class TipidAppliance {
  const TipidAppliance(
    this.id,
    this.name,
    this.watts,
    this.current,
    this.minimum,
    this.maximum,
    this.step,
    this.weight,
  );

  final String id, name;
  final int watts, current, minimum, maximum, step, weight;

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'watts': watts,
    'current_minutes': current,
    'min_minutes': minimum,
    'max_minutes': maximum,
    'step_minutes': step,
    'inconvenience_weight': weight,
  };
}

enum TipidRateBasis {
  landlordFlatRate('landlord_flat_rate'),
  billStatedRate('bill_stated_per_kwh_rate'),
  publishedBenchmark('published_benchmark');

  const TipidRateBasis(this.apiValue);
  final String apiValue;
}

class TipidPlanRequest {
  const TipidPlanRequest({
    required this.target,
    required this.rate,
    required this.rateBasis,
    required this.rateReference,
    required this.appliances,
    this.substitution,
    this.synthetic = false,
    this.fromBudget = false,
  });

  final String target, rate, rateReference;
  final TipidRateBasis rateBasis;
  final List<TipidAppliance> appliances;
  final (String, String)? substitution;
  final bool synthetic, fromBudget;

  static final targetPattern = RegExp(r'^[0-9]+(?:\.[0-9]{1,6})?$');
  static final ratePattern = RegExp(r'^[0-9]+(?:\.[0-9]+)?$');

  // Synthetic scenario from billang-ai-search fixtures/ds_linked.json.
  static const sample = TipidPlanRequest(
    target: '1.467130',
    rate: '15.0615',
    rateBasis: TipidRateBasis.publishedBenchmark,
    rateReference: 'meralco_200kwh_non_lifeline',
    synthetic: true,
    fromBudget: true,
    substitution: ('ac', 'fan'),
    appliances: [
      TipidAppliance('ac', 'Window AC', 900, 240, 120, 240, 60, 5),
      TipidAppliance('fan', 'Stand fan', 60, 240, 180, 360, 60, 3),
      TipidAppliance('pc', 'Desktop setup', 180, 240, 120, 240, 60, 2),
      TipidAppliance('tv', 'TV or console', 150, 180, 60, 180, 60, 3),
      TipidAppliance(
        'fridge',
        'Mini refrigerator',
        60,
        1440,
        1440,
        1440,
        60,
        1,
      ),
    ],
  );

  Map<String, Object> toJson() => {
    'data_origin': synthetic ? 'synthetic' : 'app_input',
    'target_source': fromBudget ? 'ds_budget' : 'manual',
    'target_kwh_reduction_per_day': target,
    'rate_php_per_kwh': rate,
    'rate_basis': rateBasis.apiValue,
    'rate_reference': rateReference,
    'algorithm': 'astar',
    if (substitution case (final ac, final fan))
      'substitution': {'ac_id': ac, 'fan_id': fan},
    'appliances': appliances.map((item) => item.toJson()).toList(),
  };
}

class TipidAdjustment {
  const TipidAdjustment(this.applianceId, this.minutes);
  final String applianceId;
  final int minutes;
}

sealed class TipidPlanResult {
  const TipidPlanResult();
}

class TipidPlanSuccess extends TipidPlanResult {
  const TipidPlanSuccess(
    this.achievedReduction,
    this.estimatedSavings,
    this.inconvenienceCost,
    this.adjustments,
  );
  final String achievedReduction, estimatedSavings;
  final int inconvenienceCost;
  final List<TipidAdjustment> adjustments;
}

class TipidNoSolution extends TipidPlanResult {
  const TipidNoSolution(this.maxReduction, this.reason);
  final String maxReduction, reason;
}

class TipidApiException implements Exception {
  const TipidApiException(this.message);
  final String message;
}

class TipidApi {
  TipidApi(this._client, this._baseUrl);

  static const configuredUrl = String.fromEnvironment('BILLANG_AI_API_URL');
  final http.Client _client;
  final String _baseUrl;

  Future<TipidPlanResult> plan(TipidPlanRequest input) async {
    final base = Uri.tryParse(_baseUrl.trim());
    final loopback = const {
      'localhost',
      '127.0.0.1',
      '::1',
      '10.0.2.2',
    }.contains(base?.host);
    if (base == null ||
        base.host.isEmpty ||
        base.hasQuery ||
        base.hasFragment ||
        base.userInfo.isNotEmpty ||
        !(base.scheme == 'https' ||
            (base.scheme == 'http' &&
                loopback &&
                !const bool.fromEnvironment('dart.vm.product')))) {
      throw const TipidApiException(
        'The Tipid-Kuryente API is not configured.',
      );
    }
    final request =
        http.Request(
            'POST',
            base.replace(
              pathSegments: [
                ...base.pathSegments.where((segment) => segment.isNotEmpty),
                'api',
                'v1',
                'ai',
                'plan-savings',
              ],
            ),
          )
          ..followRedirects = false
          ..headers['Accept'] = 'application/json'
          ..headers['Content-Type'] = 'application/json; charset=UTF-8'
          ..body = jsonEncode(input.toJson());
    try {
      final response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 422) {
        final json = jsonDecode(utf8.decode(response.bodyBytes));
        final detail = json is Map ? json['detail'] : null;
        if (detail is List &&
            detail.any(
              (item) =>
                  item is Map &&
                  item['type'] == 'problem_size_exceeds_demo_limit',
            )) {
          throw const TipidApiException(
            'Use fewer appliances or larger adjustment steps, then try again.',
          );
        }
        throw const TipidApiException(
          'The service rejected this plan. Check the target, rate, and appliance limits.',
        );
      }
      if (response.statusCode != 200) {
        throw const TipidApiException(
          'The planning service is unavailable. Try again.',
        );
      }
      final json =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      return switch (json['status']) {
        'success' => TipidPlanSuccess(
          _decimal(json, 'achieved_kwh_reduction_per_day'),
          _decimal(json, 'est_30d_peso_saved'),
          json['total_inconvenience_cost'] as int,
          List<TipidAdjustment>.unmodifiable(
            (json['adjustments'] as List<dynamic>).map(
              (item) => TipidAdjustment(
                item['appliance_id'] as String,
                item['change_minutes_per_day'] as int,
              ),
            ),
          ),
        ),
        'no_solution' => TipidNoSolution(
          _decimal(json, 'max_achievable_kwh_reduction_per_day'),
          json['reason'] as String,
        ),
        _ => throw const FormatException('Unknown plan status'),
      };
    } on TimeoutException {
      throw const TipidApiException(
        'The planning request timed out. Try again.',
      );
    } on http.ClientException {
      throw const TipidApiException(
        'Could not reach the planning service. Check your connection and try again.',
      );
    } on FormatException {
      throw const TipidApiException(
        'The planning service returned an invalid response.',
      );
    } on TypeError {
      throw const TipidApiException(
        'The planning service returned an invalid response.',
      );
    }
  }

  String _decimal(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! String || !TipidPlanRequest.ratePattern.hasMatch(value)) {
      throw FormatException('Invalid $key');
    }
    return value;
  }
}
