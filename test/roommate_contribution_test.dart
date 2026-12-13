import 'package:billang/features/bills/roommate_bill_screen.dart';
import 'package:billang/features/home/home_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Collector sees method and reference before confirming', (
    tester,
  ) async {
    var confirmed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ContributionReviewCard(
            name: 'Dan',
            payment: const {
              'amount': 75,
              'bill_payment_details': {
                'method': 'gcash',
                'reference_number': '1234',
              },
            },
            onConfirm: () => confirmed = true,
          ),
        ),
      ),
    );
    expect(find.text('Dan'), findsOneWidget);
    expect(find.text('GCash'), findsOneWidget);
    expect(find.text('Reference · 1234'), findsOneWidget);
    expect(confirmed, isFalse);
    await tester.tap(find.text('Confirm ₱ 75'));
    expect(confirmed, isTrue);
  });

  testWidgets(
    'Roommate validates amount and submits selected method and reference',
    (tester) async {
      await tester.view.resetOnFinish();
      (num, String, String)? recorded;
      await tester.pumpWidget(
        MaterialApp(
          home: RoommateContributionScreen(
            category: 'electricity',
            title: 'Electricity',
            dueLabel: 'Due Sat, Nov 28',
            owed: 150,
            available: 15000,
            collector: 'Ana',
            onRecord: (amount, method, reference) async {
              recorded = (amount, method, reference);
            },
          ),
        ),
      );
      final amount = find.byType(TextFormField).first;
      expect(tester.widget<TextFormField>(amount).controller!.text, '150.00');
      await tester.enterText(amount, '151');
      await tester.tap(find.text('Submit for confirmation'));
      await tester.pump();
      expect(find.text('Enter up to ₱150.'), findsOneWidget);
      expect(recorded, isNull);
      await tester.tap(find.text('Half ₱75'));
      await tester.pump();
      expect(tester.widget<TextFormField>(amount).controller!.text, '75.00');
      await tester.tap(find.text('Maya'));
      await tester.enterText(find.byType(TextFormField).last, ' 1234 ');
      await tester.tap(find.text('Submit for confirmation'));
      await tester.pumpAndSettle();
      expect(recorded, (75, 'maya', '1234'));
      expect(tester.takeException(), isNull);
    },
  );
}

extension on TestFlutterView {
  Future<void> resetOnFinish() async {
    devicePixelRatio = 1;
    physicalSize = const Size(390, 844);
    addTearDown(reset);
  }
}
