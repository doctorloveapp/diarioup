import 'package:flutter/material.dart';

import '../../domain/circulars/circular.dart';
import '../design_system/diarioup_tokens.dart';
import '../l10n/circular_copy.dart';
import 'attachment_pinch_zoom.dart';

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
  late List<int> _columns = _columnsFor(widget.sheets[_selection]);
  final _horizontal = ScrollController();
  final _vertical = ScrollController();

  @override
  void dispose() {
    _horizontal.dispose();
    _vertical.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      AttachmentPinchZoom(builder: _buildSheet);

  Widget _buildSheet(
    BuildContext context,
    double scale,
    ScrollPhysics? physics,
  ) {
    final sheet = widget.sheets[_selection];
    final columns = _columns;
    final columnWidth = 6.0 * DiarioUpSpacing.lg * scale;
    final numberWidth = 2.0 * DiarioUpSpacing.lg * scale;
    final colors = Theme.of(context).colorScheme;
    final body = Theme.of(context).textTheme.bodyMedium!;
    final cellStyle = body.copyWith(fontSize: body.fontSize! * scale);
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
                  setState(() {
                    _selection = value;
                    _columns = _columnsFor(widget.sheets[value]);
                  });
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
                physics: physics,
                child: SizedBox(
                  width: numberWidth + columnWidth * columns.length,
                  child: Column(
                    children: [
                      ColoredBox(
                        color: colors.surfaceContainerHigh,
                        child: Row(
                          children: [
                            SizedBox(width: numberWidth),
                            for (final column in columns)
                              SizedBox(
                                width: columnWidth,
                                child: Center(
                                  child: Text(
                                    _letter(column),
                                    style: cellStyle,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView.builder(
                          controller: _vertical,
                          physics: physics,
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
                                        style: cellStyle,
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
                                          style: cellStyle,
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

List<int> _columnsFor(CircularSheet sheet) =>
    {for (final row in sheet.rows) ...row.cells.keys}.toList()..sort();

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
