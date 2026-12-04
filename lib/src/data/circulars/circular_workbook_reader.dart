import 'dart:isolate';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../../domain/circulars/circular.dart';
import 'circular_archive.dart';

Future<CircularWorkbook> readCircularWorkbook(Uint8List bytes) =>
    Isolate.run(() => _WorkbookReader(bytes).read());

final class _WorkbookReader {
  _WorkbookReader(Uint8List bytes) : _archive = CircularArchive(bytes);

  final CircularArchive _archive;
  var _cellCount = 0;
  var _textSize = 0;

  CircularWorkbook read() {
    final workbook =
        _archive.xml('xl/workbook.xml') ?? (throw const FormatException());
    final relationships =
        _archive.xml('xl/_rels/workbook.xml.rels') ??
        (throw const FormatException());
    final paths = <String, String>{};
    String? stringsPath;
    String? stylesPath;
    for (final link in relationships.childElements) {
      if (link.getAttribute('TargetMode') == 'External') continue;
      final target = Uri.tryParse(link.getAttribute('Target') ?? '');
      if (target == null ||
          target.hasScheme ||
          target.hasAuthority ||
          target.hasQuery ||
          target.hasFragment) {
        continue;
      }
      final path = Uri.parse(
        '/xl/workbook.xml',
      ).resolveUri(target).path.substring(1);
      final type = link.getAttribute('Type')?.split('/').last;
      switch (type) {
        case 'worksheet':
          final id = link.getAttribute('Id');
          if (id != null) paths[id] = path;
        case 'sharedStrings':
          stringsPath = path;
        case 'styles':
          stylesPath = path;
      }
    }
    final sharedStrings = [
      for (final item
          in _archive.xml(stringsPath)?.childElements ?? const <XmlElement>[])
        if (item.name.local == 'si') _richText(item),
    ];
    final dateStyles = _dateStyles(_archive.xml(stylesPath));
    final date1904 = const {
      '1',
      'true',
    }.contains(_child(workbook, 'workbookPr')?.getAttribute('date1904'));
    final sheets = <CircularSheet>[];
    for (final sheet
        in _child(workbook, 'sheets')?.childElements ?? const <XmlElement>[]) {
      final id = sheet.attributes
          .where(
            (attribute) =>
                attribute.name.local == 'id' && attribute.namespaceUri != null,
          )
          .firstOrNull
          ?.value;
      final path = paths[id];
      if (path == null) continue;
      if (sheets.length >= 100) throw const FormatException();
      final data =
          _child(_archive.xml(path), 'sheetData') ??
          (throw const FormatException());
      final rows = <CircularSheetRow>[];
      var rowNumber = 0;
      for (final row in data.childElements) {
        if (row.name.local != 'row') continue;
        rowNumber = int.tryParse(row.getAttribute('r') ?? '') ?? rowNumber + 1;
        final cells = <int, String>{};
        var column = -1;
        for (final cell in row.childElements) {
          if (cell.name.local != 'c') continue;
          if (++_cellCount > 100000) throw const FormatException();
          column = _column(cell.getAttribute('r')) ?? column + 1;
          final value = _value(cell, sharedStrings, dateStyles, date1904);
          if (value.isEmpty) continue;
          _textSize += value.length;
          if (_textSize > 3000000 || column >= 16384) {
            throw const FormatException();
          }
          cells[column] = value;
        }
        if (cells.isNotEmpty) rows.add(CircularSheetRow(rowNumber, cells));
      }
      sheets.add(
        CircularSheet(name: sheet.getAttribute('name') ?? '', rows: rows),
      );
    }
    if (sheets.isEmpty) throw const FormatException();
    return sheets;
  }
}

XmlElement? _child(XmlElement? parent, String name) => parent?.childElements
    .where((element) => element.name.local == name)
    .firstOrNull;

String _richText(XmlElement? parent) =>
    (parent?.childElements ?? const <XmlElement>[])
        .map(
          (node) => switch (node.name.local) {
            't' => node.innerText,
            'r' => _child(node, 't')?.innerText ?? '',
            _ => '',
          },
        )
        .join();

int? _column(String? ref) {
  if (ref == null) return null;
  final letters = RegExp(r'^([A-Z]{1,3})[0-9]+$').firstMatch(ref)?.group(1);
  if (letters == null) throw const FormatException();
  return letters.codeUnits.fold(
        0,
        (total, letter) => total * 26 + letter - 64,
      ) -
      1;
}

Set<int> _dateStyles(XmlElement? styles) {
  final custom = <int>{};
  for (final format
      in _child(styles, 'numFmts')?.childElements ?? const <XmlElement>[]) {
    final id = int.tryParse(format.getAttribute('numFmtId') ?? '');
    final code = format
        .getAttribute('formatCode')
        ?.replaceAll(RegExp(r'"[^"]*"|\\.|\[[^\]]*\]'), '');
    if (id != null &&
        code != null &&
        RegExp('[dy]', caseSensitive: false).hasMatch(code)) {
      custom.add(id);
    }
  }
  return {
    for (final (index, format)
        in (_child(styles, 'cellXfs')?.childElements ?? const <XmlElement>[])
            .indexed)
      if (int.tryParse(format.getAttribute('numFmtId') ?? '') case final int id)
        if ({14, 15, 16, 17, 22}.contains(id) || custom.contains(id)) index,
  };
}

String _value(
  XmlElement cell,
  List<String> strings,
  Set<int> dateStyles,
  bool date1904,
) {
  final value = _child(cell, 'v')?.innerText ?? '';
  switch (cell.getAttribute('t')) {
    case 'inlineStr':
      return _richText(_child(cell, 'is'));
    case 's':
      final index = int.tryParse(value);
      if (index == null || index < 0 || index >= strings.length) {
        throw const FormatException();
      }
      return strings[index];
    case 'b':
      return value == '1' ? 'VERO' : 'FALSO';
    case 'd':
      final date = DateTime.tryParse(value);
      return date == null ? value : _date(date);
    case null || 'n':
      final serial = double.tryParse(value);
      if (dateStyles.contains(int.tryParse(cell.getAttribute('s') ?? '0')) &&
          serial != null &&
          serial.isFinite &&
          serial >= 0 &&
          serial < 2958466) {
        final origin = date1904
            ? DateTime.utc(1904)
            : DateTime.utc(1899, 12, serial < 60 ? 31 : 30);
        return _date(origin.add(Duration(days: serial.floor())));
      }
  }
  return value;
}

String _date(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
