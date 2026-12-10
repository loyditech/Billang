import 'dart:convert';

import 'package:billang/features/kuryente/kuryente_screen.dart';
import 'package:billang/tipid/tipid_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'tipid_api_test.dart' show response;

void main() {
  testWidgets('opens the savings planner from Kuryente without readings', (
    tester,
  ) async {
    final client = (await tester.runAsync(
      () async => SupabaseClient(
        'https://example.test',
        'test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          expect(request.url.path, '/rest/v1/rpc/billang_kuryente_summary');
          return http.Response(
            '{"member_count":2,"readings":[]}',
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      ),
    ))!;
    addTearDown(client.dispose);
    await tester.binding.setSurfaceSize(const Size(390, 750));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: KuryenteScreen(client: client, room: const {'id': 'test-room'}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Estimate'), findsOneWidget);
    await tester.tap(find.text('Savings planner'));
    await tester.pumpAndSettle();
    expect(find.byType(TipidScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Estimate'), findsOneWidget);
    expect(find.byType(TipidScreen), findsNothing);
  });

  testWidgets('shows sample savings in the planner on a phone', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 750));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: TipidScreen(
          apiUrl: 'https://example.test',
          createClient: () => MockClient((_) async {
            calls++;
            return http.Response(response, 200);
          }),
        ),
      ),
    );
    expect(calls, 0);
    await tester.tap(find.text('Try sample plan'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('₱759.10'), findsOneWidget);
    expect(find.text('Window AC: 120 min less per day'), findsOneWidget);
    expect(find.text('Stand fan: 120 min more per day'), findsOneWidget);
  });

  testWidgets('manual plan validates fields and reports an unreachable goal', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 750));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final requests = <Map<String, dynamic>>[];
    await tester.pumpWidget(
      MaterialApp(
        home: TipidScreen(
          apiUrl: 'https://example.test',
          createClient: () => MockClient((request) async {
            requests.add(jsonDecode(request.body) as Map<String, dynamic>);
            return http.Response('''{
          "status":"no_solution", "max_achievable_kwh_reduction_per_day":"0.050000",
          "reason":"target_exceeds_exact_capacity"
        }''', 200);
          }),
        ),
      ),
    );

    Future<void> tap(String label) async {
      final finder = find.text(label).last;
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> enter(String label, String value) async {
      final finder = find.widgetWithText(TextFormField, label);
      await tester.ensureVisible(finder);
      await tester.enterText(finder, value);
      await tester.pumpAndSettle();
    }

    await tap('Build savings plan');
    expect(requests, isEmpty);
    await enter('Daily reduction target (kWh)', '1.5');
    await enter('Rate (₱ per kWh)', '14.25');
    await enter('Rate reference', 'Room tariff');
    await tap('Add appliance');
    await enter('Appliance name', 'Desk fan');
    await enter('Power (W)', '50');
    await enter('Current minutes/day', '60');
    await enter('Maximum minutes/day', '60');
    await tap('Save appliance');
    await tap('Build savings plan');
    expect(requests.single['data_origin'], 'app_input');
    expect(requests.single['target_kwh_reduction_per_day'], '1.5');
    expect((requests.single['appliances'] as List).single['name'], 'Desk fan');
    expect(find.text('No plan meets this goal'), findsOneWidget);
  });

  testWidgets('explains when the planner API URL is missing', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: TipidScreen(apiUrl: '')));
    expect(find.text('Planning service is not configured.'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Try sample plan'),
          )
          .onPressed,
      isNull,
    );
  });
}
