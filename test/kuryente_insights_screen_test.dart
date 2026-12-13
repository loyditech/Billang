import 'package:billang/features/kuryente/kuryente_insights_screen.dart';
import 'package:billang/features/kuryente/kwh_per_day_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'kuryente_api_test.dart' show analysisJson, period;

void main() {
  testWidgets('opens insights from usage history on a phone and returns', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: KwhPerDayScreen(
            readings: [period(1, 11, 0, 60), period(11, 21, 60, 130)],
          ),
        ),
      ),
    );

    await tester.tap(find.text('Electricity insights'));
    await tester.pumpAndSettle();
    expect(find.byType(KuryenteInsightsScreen), findsOneWidget);
    expect(find.text('Compare daily usage'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('kWh per day'), findsOneWidget);
    expect(find.byType(KuryenteInsightsScreen), findsNothing);
  });

  testWidgets('sends readings only on action and retries failed requests', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: KuryenteInsightsScreen(
          baseUrl: 'https://example.test',
          readings: [period(1, 11, 0, 60), period(11, 21, 60, 130)],
          createClient: () => MockClient((_) async {
            calls++;
            return calls == 1
                ? http.Response('', 503)
                : http.Response(analysisJson, 200);
          }),
        ),
      ),
    );
    expect(calls, 0);
    await tester.tap(find.text('Analyze readings'));
    await tester.pumpAndSettle();
    expect(find.textContaining('service is unavailable'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('7.0000 kWh per day'), findsOneWidget);
    expect(find.text('+16.67% daily usage vs. prior period'), findsOneWidget);
  });

  testWidgets('disables online analysis when no service URL is configured', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: KuryenteInsightsScreen(
          baseUrl: '',
          readings: [period(1, 11, 0, 60)],
          createClient: () =>
              MockClient((_) async => throw StateError('Unexpected request')),
        ),
      ),
    );
    expect(
      find.textContaining('Online insights are not configured'),
      findsOneWidget,
    );
    expect(find.text('Analyze readings'), findsNothing);
  });
}
