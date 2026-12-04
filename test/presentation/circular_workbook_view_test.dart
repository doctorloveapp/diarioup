import 'package:diarioup/src/domain/circulars/circular.dart';
import 'package:diarioup/src/presentation/widgets/circular_workbook_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('apre il foglio indicizzato e permette di cambiare foglio', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CircularWorkbookView(
            initialSheet: 1,
            sheets: [
              CircularSheet(
                name: 'Recapiti',
                rows: [
                  CircularSheetRow(2, {0: 'Segreteria'}),
                ],
              ),
              CircularSheet(
                name: 'Scadenze',
                rows: [
                  CircularSheetRow(3, {2: 'Pagamento'}),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Pagamento'), findsOneWidget);
    expect(find.text('C'), findsOneWidget);
    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recapiti').last);
    await tester.pumpAndSettle();
    expect(find.text('Segreteria'), findsOneWidget);
    expect(find.text('Pagamento'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
