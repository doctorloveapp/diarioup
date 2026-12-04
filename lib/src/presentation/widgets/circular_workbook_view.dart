import 'package:flutter/material.dart';

import '../../domain/circulars/circular.dart';
import '../design_system/diarioup_tokens.dart';
import '../l10n/circular_copy.dart';

final class CircularWorkbookView extends StatefulWidget {
  const CircularWorkbookView({
    super.key,
    required this.sheets,
    required this.initialSheet,
  });
  final CircularWorkbook sheets;
  final int initialSheet;

  @override
  State<CircularWorkbookView> createState() => _CircularWorkbookViewState();
}

final class _CircularWorkbookViewState extends State<CircularWorkbookView> {
  late int _selection = widget.initialSheet.clamp(0, widget.sheets.length - 1);
  final _horizontal = ScrollController();
  final _vertical = ScrollController();

  @override
  void dispose() {
    _horizontal.dispose();
    _vertical.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sheet = widget.sheets[_selection];
    final columns = {for (final row in sheet.rows) ...row.cells.keys}.toList()
      ..sort();
    const columnWidth = 6.0 * DiarioUpSpacing.lg;
    const numberWidth = 2.0 * DiarioUpSpacing.lg;
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(DiarioUpSpacing.md),
          child: InputDecorator(
            decoration: const InputDecoration(
              labelText: CircularCopy.chooseSheet,
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                isDense: true,
                isExpanded: true,
                value: _selection,
                onChanged: (value) {
                  if (value == null) return;
                  if (_horizontal.hasClients) _horizontal.jumpTo(0);
                  if (_vertical.hasClients) _vertical.jumpTo(0);
                  setState(() => _selection = value);
                },
                items: [
                  for (final (index, item) in widget.sheets.indexed)
                    DropdownMenuItem(
                      value: index,
                      child: Text(item.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (columns.isEmpty)
          const Expanded(child: Center(child: Text(CircularCopy.emptySheet)))
        else
          Expanded(
            child: Scrollbar(
              controller: _horizontal,
              thumbVisibility: true,
              notificationPredicate: (event) =>
                  event.metrics.axis == Axis.horizontal,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                controller: _horizontal,
                child: SizedBox(
                  width: numberWidth + columnWidth * columns.length,
                  child: Column(
                    children: [
                      ColoredBox(
                        color: colors.surfaceContainerHigh,
                        child: Row(
                          children: [
                            const SizedBox(width: numberWidth),
                            for (final column in columns)
                              SizedBox(
                                width: columnWidth,
                                child: Center(child: Text(_letter(column))),
                              ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView.builder(
                          controller: _vertical,
                          itemCount: sheet.rows.length,
                          itemBuilder: (context, index) {
                            final row = sheet.rows[index];
                            return ColoredBox(
                              color: index.isEven
                                  ? colors.surface
                                  : colors.surfaceContainerLow,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: numberWidth,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: DiarioUpSpacing.sm,
                                      ),
                                      child: Text(
                                        '${row.number}',
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  ),
                                  for (final column in columns)
                                    SizedBox(
                                      width: columnWidth,
                                      child: Padding(
                                        padding: const EdgeInsets.all(
                                          DiarioUpSpacing.sm,
                                        ),
                                        child: SelectableText(
                                          row.cells[column] ?? '',
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

String _letter(int column) {
  var remaining = column + 1;
  var label = '';
  while (remaining > 0) {
    remaining--;
    label = String.fromCharCode(65 + remaining % 26) + label;
    remaining ~/= 26;
  }
  return label;
}
