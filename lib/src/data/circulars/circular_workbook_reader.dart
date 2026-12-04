import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart'
    show InputMemoryStream, ZipDirectory, ZipFileHeader, getCrc32;
import 'package:xml/xml.dart';

import '../../domain/circulars/circular.dart';

Future<CircularWorkbook> readCircularWorkbook(Uint8List bytes) =>
    Isolate.run(() => _WorkbookReader(bytes).read());

final class _WorkbookReader {
  _WorkbookReader(this.bytes);

  final Uint8List bytes;
  final _parts = <String, ZipFileHeader>{};
  var _expandedSize = 0;
  var _cellCount = 0;
  var _textSize = 0;

  CircularWorkbook read() {
    final directory = ZipDirectory()..read(InputMemoryStream(bytes));
    if (directory.fileHeaders.length > 1024) throw const FormatException();
    for (final entry in directory.fileHeaders) {
      if (_parts.containsKey(entry.filename)) throw const FormatException();
      _parts[entry.filename] = entry;
    }

    final workbook = _xml('xl/workbook.xml') ?? (throw const FormatException());
    final relationships =
        _xml('xl/_rels/workbook.xml.rels') ?? (throw const FormatException());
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
          in _xml(stringsPath)?.childElements ?? const <XmlElement>[])
        if (item.name.local == 'si') _richText(item),
    ];
    final dateStyles = _dateStyles(_xml(stylesPath));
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
          _child(_xml(path), 'sheetData') ?? (throw const FormatException());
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

  XmlElement? _xml(String? path) {
    final entry = _parts[path];
    if (entry == null) return null;
    final size = entry.uncompressedSize;
    if (size < 0 ||
        size > 8 * 1024 * 1024 ||
        (_expandedSize += size) > 24 * 1024 * 1024) {
      throw const FormatException();
    }

    // Read only referenced parts, with a bound on actual decompressed bytes.
    final offset = entry.localHeaderOffset;
    if (offset < 0 || offset + 30 > bytes.length) throw const FormatException();
    final header = ByteData.sublistView(bytes, offset, offset + 30);
    if (header.getUint32(0, Endian.little) != 0x04034b50 ||
        header.getUint16(6, Endian.little) & 1 != 0) {
      throw const FormatException();
    }
    final start =
        offset +
        30 +
        header.getUint16(26, Endian.little) +
        header.getUint16(28, Endian.little);
    final end = start + entry.compressedSize;
    if (end > bytes.length || end < start || start > bytes.length) {
      throw const FormatException();
    }
    final compressed = Uint8List.sublistView(bytes, start, end);
    final Uint8List content;
    switch (entry.compressionMethod) {
      case 0:
        content = compressed;
      case 8:
        final sink = _InflatedPart(size);
        final decoder = ZLibDecoder(raw: true).startChunkedConversion(sink);
        for (var index = 0; index < compressed.length; index += 1024) {
          decoder.add(
            Uint8List.sublistView(
              compressed,
              index,
              (index + 1024).clamp(0, compressed.length),
            ),
          );
        }
        decoder.close();
        content = sink.bytes.takeBytes();
      default:
        throw const FormatException();
    }
    if (content.length != size || getCrc32(content) != entry.crc32) {
      throw const FormatException();
    }
    final xml = utf8.decode(content);
    if (xml.contains('<!DOCTYPE')) throw const FormatException();
    return XmlDocument.parse(xml).rootElement;
  }
}

final class _InflatedPart implements Sink<List<int>> {
  _InflatedPart(this.limit);
  final int limit;
  final bytes = BytesBuilder(copy: false);

  @override
  void add(List<int> data) {
    if (bytes.length + data.length > limit) throw const FormatException();
    bytes.add(data);
  }

  @override
  void close() {}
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
