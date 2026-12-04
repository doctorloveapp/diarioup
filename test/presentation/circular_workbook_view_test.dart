import 'package:diarioup/src/domain/circulars/circular.dart';
import 'package:diarioup/src/presentation/widgets/circular_workbook_view.dart';
import 'package:diarioup/src/presentation/widgets/circular_document_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('il gesto a due dita ingrandisce e riduce un foglio XLSX', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CircularWorkbookView(
            initialSheet: 0,
            sheets: [
              CircularSheet(
                name: 'Avvisi',
                rows: [
                  CircularSheetRow(1, {0: 'Ritrovo'}),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    double size() => tester
        .widget<SelectableText>(find.byType(SelectableText))
        .style!
        .fontSize!;
    final initial = size();
    await _pinch(tester, expand: true);
    final larger = size();
    expect(larger, greaterThan(initial));
    await _pinch(tester, expand: false);
    expect(size(), lessThan(larger));
    expect(tester.takeException(), isNull);
  });

  testWidgets('il gesto a due dita ingrandisce e riduce il testo DOCX', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CircularDocumentView(
            initialPage: 1,
            pages: [CircularPage(number: 1, text: 'Contenuto Word')],
          ),
        ),
      ),
    );
    double size() =>
        tester.widget<Text>(find.text('Contenuto Word')).style!.fontSize!;
    final initial = size();
    await _pinch(tester, expand: true);
    final larger = size();
    expect(larger, greaterThan(initial));
    await _pinch(tester, expand: false);
    expect(size(), lessThan(larger));
    expect(tester.takeException(), isNull);
  });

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

Future<void> _pinch(WidgetTester tester, {required bool expand}) async {
  final left = await tester.startGesture(
    Offset(expand ? 110 : 70, 180),
    pointer: 1,
  );
  final right = await tester.startGesture(
    Offset(expand ? 210 : 250, 180),
    pointer: 2,
  );
  await tester.pump();
  await left.moveTo(Offset(expand ? 70 : 110, 180));
  await right.moveTo(Offset(expand ? 250 : 210, 180));
  await tester.pump();
  await left.up();
  await right.up();
  await tester.pumpAndSettle();
}
