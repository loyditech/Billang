import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'kuryente_models.dart';

class KuryenteApiException implements Exception {
  const KuryenteApiException(this.message);

  final String message;
}

class KuryenteBenchmark {
  KuryenteBenchmark.fromJson(Map<String, dynamic> json)
    : month = json['latest_billing_month'] as String,
      rate = _decimal(json, 'latest_rate_php_per_kwh'),
      reference = json['rate_reference'] as String;

  final String month;
  final String rate;
  final String reference;
}

class KuryenteAnalysis {
  KuryenteAnalysis.fromJson(Map<String, dynamic> json)
    : this._(
        json['latest_period'] as Map<String, dynamic>,
        json['comparison'] as Map<String, dynamic>?,
      );

  KuryenteAnalysis._(Map<String, dynamic> latest, Map<String, dynamic>? prior)
    : days = latest['billing_days'] as int,
      totalKwh = _decimal(latest, 'total_kwh'),
      dailyKwh = _decimal(latest, 'kwh_per_day'),
      normalizedKwh = _decimal(latest, 'normalized_30d_kwh'),
      estimated30DayCost = _optionalDecimal(latest, 'estimated_30d_cost_php'),
      hasComparison = prior != null,
      dailyChangePercent = prior == null
          ? null
          : _optionalDecimal(prior, 'kwh_per_day_pct_change');

  final int days;
  final String totalKwh;
  final String dailyKwh;
  final String normalizedKwh;
  final String? estimated30DayCost;
  final bool hasComparison;
  final String? dailyChangePercent;
}

String _decimal(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || !RegExp(r'^-?[0-9]+(?:\.[0-9]+)?$').hasMatch(value)) {
    throw FormatException('Invalid decimal: $key');
  }
  return value;
}

String? _optionalDecimal(Map<String, dynamic> json, String key) =>
    json[key] == null ? null : _decimal(json, key);

class KuryenteApi {
  KuryenteApi(this._client, this._baseUrl);

  static const configuredUrl = String.fromEnvironment('BILLANG_DS_API_URL');
  final http.Client _client;
  final String _baseUrl;

  // Use at most the two newest compatible periods. Never invent readings to
  // bridge an overlap or reset, and never skip the latest in favor of old data.
  static List<KuryentePeriod> selectPeriods(List<KuryentePeriod> history) {
    if (history.isEmpty) return [];
    final sorted = [...history]..sort((a, b) => a.endDate.compareTo(b.endDate));
    final latest = sorted.last;
    bool eligible(KuryentePeriod p) =>
        !p.meterReset &&
        p.endDate.isAfter(p.startDate) &&
        p.startKwh >= 0 &&
        p.endKwh >= p.startKwh &&
        p.endKwh - p.startKwh == p.kwhUsed;
    if (!eligible(latest)) return [];
    if (sorted.length > 1) {
      final previous = sorted[sorted.length - 2];
      if (eligible(previous) &&
          (latest.startDate.isAfter(previous.endDate) ||
              (latest.startDate == previous.endDate &&
                  latest.startKwh == previous.endKwh))) {
        return [previous, latest];
      }
    }
    return [latest];
  }

  Future<KuryenteBenchmark> benchmark() =>
      _request('rates', parse: KuryenteBenchmark.fromJson);

  Future<KuryenteAnalysis> analyze(
    List<KuryentePeriod> history, {
    KuryenteBenchmark? benchmark,
  }) async {
    final periods = selectPeriods(history);
    if (periods.isEmpty) {
      throw const KuryenteApiException(
        'No compatible meter readings to analyze.',
      );
    }
    return _request(
      'analyze-consumption',
      body: {
        'data_origin': 'app_input',
        'periods': [
          for (final (index, period) in periods.indexed)
            {
              'period_id': 'period-${index + 1}',
              'start_date': period.startDate.toIso8601String().split('T').first,
              'end_date': period.endDate.toIso8601String().split('T').first,
              'start_reading_kwh': period.startKwh.toString(),
              'end_reading_kwh': period.endKwh.toString(),
              if (benchmark != null && index == periods.length - 1) ...{
                'rate_php_per_kwh': benchmark.rate,
                'rate_basis': 'published_benchmark',
                'rate_reference': benchmark.reference,
              },
            },
        ],
      },
      parse: KuryenteAnalysis.fromJson,
    );
  }

  Future<T> _request<T>(
    String endpoint, {
    Map<String, Object?>? body,
    required T Function(Map<String, dynamic>) parse,
  }) async {
    final base = Uri.tryParse(_baseUrl.trim());
    final localHttp =
        base?.scheme == 'http' &&
        !const bool.fromEnvironment('dart.vm.product') &&
        const {
          'localhost',
          '127.0.0.1',
          '::1',
          '10.0.2.2',
        }.contains(base?.host);
    if (base == null ||
        !(base.scheme == 'https' || localHttp) ||
        !base.hasAuthority ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment) {
      throw const KuryenteApiException(
        'The electricity analysis service is not configured.',
      );
    }
    final uri = base.replace(
      pathSegments: [
        ...base.pathSegments.where((segment) => segment.isNotEmpty),
        'api',
        'v1',
        'ds',
        endpoint,
      ],
    );
    // Do not forward meter readings to an unconfigured redirect destination.
    final request = http.Request(body == null ? 'GET' : 'POST', uri)
      ..followRedirects = false
      ..headers['Accept'] = 'application/json';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=UTF-8';
      request.body = jsonEncode(body);
    }
    try {
      final response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 422) {
        throw const KuryenteApiException(
          'The service could not analyze these readings. Check the meter values and dates.',
        );
      }
      if (response.statusCode != 200) {
        throw const KuryenteApiException(
          'The electricity analysis service is unavailable. Try again.',
        );
      }
      return parse(
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
      );
    } on TimeoutException {
      throw const KuryenteApiException(
        'The electricity analysis request timed out. Try again.',
      );
    } on http.ClientException {
      throw const KuryenteApiException(
        'Could not reach the electricity analysis service. Check your connection and try again.',
      );
    } on FormatException {
      throw const KuryenteApiException(
        'The electricity analysis service returned an invalid response.',
      );
    } on TypeError {
      throw const KuryenteApiException(
        'The electricity analysis service returned an invalid response.',
      );
    }
  }
}
