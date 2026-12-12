import 'dart:convert';

import 'package:billang/features/reminders/reminder_notifications.dart';
import 'package:billang/features/reminders/reminder_screen.dart';
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride, TargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
// Supabase uses this HTTP client. The test substitutes its transport.
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  testWidgets(
    'Schedules bill nudges and cancels them after a full contribution',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      const room = {'id': 'room-1', 'collector_id': 'collector'};
      final now = DateTime.now();
      final date = DateTime(now.year, now.month, now.day + 3);
      final due = date.toIso8601String().split('T').first;
      var paid = false;
      final client = (await tester.runAsync(
        () async => SupabaseClient(
          'https://example.invalid',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
          httpClient: MockClient(
            (request) async => http.Response(
              jsonEncode(
                request.url.path.endsWith('/rpc/my_reminder_token')
                    ? 'device-token'
                    : [
                        {
                          'id': 'bill-1',
                          'room_id': 'room-1',
                          'title': 'Electricity',
                          'category': 'electricity',
                          'total_amount': 300,
                          'due_date': due,
                          'paid_to_landlord_at': null,
                          'bill_shares': [
                            {
                              'user_id': 'roommate',
                              'share_amount': 150,
                              'confirmed_amount': 0,
                            },
                          ],
                          'bill_payments': [
                            if (paid)
                              {
                                'user_id': 'roommate',
                                'status': 'pending',
                                'amount': 150,
                                'created_at': now.toUtc().toIso8601String(),
                              },
                          ],
                        },
                      ],
              ),
              200,
              headers: {'content-type': 'application/json'},
              request: request,
            ),
          ),
        ),
      ))!;
      String jwtPart(Map<String, Object> value) =>
          base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
      final token =
          '${jwtPart({'alg': 'HS256'})}.'
          '${jwtPart({'exp': now.add(const Duration(days: 1)).millisecondsSinceEpoch ~/ 1000})}.'
          'test';
      await client.auth.setInitialSession(
        jsonEncode({
          'access_token': token,
          'token_type': 'bearer',
          'user': {
            'id': 'roommate',
            'aud': 'authenticated',
            'created_at': '2026-01-01',
          },
        }),
      );
      var enabled = false;
      var scheduled = <Map<dynamic, dynamic>>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        reminderChannel,
        (call) async {
          switch (call.method) {
            case 'enabled':
              return enabled;
            case 'setEnabled':
              enabled = call.arguments['enabled'] as bool;
              return enabled;
            case 'sync':
              scheduled = List<Map<dynamic, dynamic>>.from(
                call.arguments['items'] as List,
              );
            case 'consumeTap':
              return false;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          reminderChannel,
          null,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReminderScreen(
              client: client,
              rooms: const [room],
              room: room,
              onSelectTab: (_) {},
              visible: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Could not refresh reminders. Try again.'),
        findsNothing,
      );
      expect(find.text('Record \u20b1150'), findsOneWidget);
      await tester.ensureVisible(find.byType(Switch));
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      final expectedOffsets = [-3, 0, 1];
      expect(
        scheduled.map((item) => item['key']),
        expectedOffsets.map((offset) => 'bill-1:$offset'),
      );
      expect(
        scheduled.map((item) => item['time']),
        expectedOffsets.map(
          (offset) => DateTime(
            date.year,
            date.month,
            date.day + offset,
            8,
          ).millisecondsSinceEpoch,
        ),
      );
      paid = true;
      refreshBillieReminders();
      await tester.pumpAndSettle();
      expect(scheduled, isEmpty);
      expect(find.text('Record \u20b1150'), findsNothing);
      expect(
        find.text(
          'Your \u20b1150 Electricity contribution is waiting for collector confirmation.',
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(client.dispose);
    },
  );
}
