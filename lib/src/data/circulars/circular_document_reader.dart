import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../../domain/circulars/circular.dart';
import 'circular_archive.dart';

Future<List<CircularPage>> readCircularDocument(
  Uint8List bytes,
  CircularAttachmentFormat format,
) => Isolate.run(() {
  final sections = _Sections();
  switch (format) {
    case CircularAttachmentFormat.docx:
      final archive = CircularArchive(bytes);
      final root = archive.xml('word/document.xml');
      final body = root?.childElements
          .where((node) => node.name.local == 'body')
          .firstOrNull;
      if (body == null) throw const FormatException();
      _blocks(body, sections, word: true);
      for (final name in archive.names.where(
        (name) => RegExp(
          r'^word/(?:header\d+|footer\d+|footnotes|endnotes)\.xml$',
        ).hasMatch(name),
      )) {
        if (archive.xml(name) case final part?) {
          _blocks(part, sections, word: true);
        }
      }
    case CircularAttachmentFormat.odt:
      final archive = CircularArchive(bytes);
      final root = archive.xml('content.xml');
      final body = root?.childElements
          .where((node) => node.name.local == 'body')
          .firstOrNull;
      final document = body?.childElements
          .where((node) => node.name.local == 'text')
          .firstOrNull;
      if (document == null) throw const FormatException();
      _blocks(document, sections, word: false);
    case CircularAttachmentFormat.txt || CircularAttachmentFormat.csv:
      for (final line in const LineSplitter().convert(_decodeText(bytes))) {
        sections.add(line);
      }
    default:
      throw const FormatException();
  }
  return sections.finish();
});

String _decodeText(Uint8List bytes) {
  if (bytes.length > 6 * 1024 * 1024) throw const FormatException();
  if (bytes.length >= 2) {
    final bom = (bytes[0], bytes[1]);
    final endian = switch (bom) {
      (255, 254) => Endian.little,
      (254, 255) => Endian.big,
      _ => null,
    };
    if (endian != null) {
      if (bytes.length.isOdd) throw const FormatException();
      final data = ByteData.sublistView(bytes);
      return String.fromCharCodes([
        for (var index = 2; index < bytes.length; index += 2)
          data.getUint16(index, endian),
      ]);
    }
  }
  final String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    return _validateText(latin1.decode(bytes));
  }
  return _validateText(text);
}

String _validateText(String text) {
  if (RegExp(r'[\x00-\x08\x0B\x0E-\x1F]').hasMatch(text)) {
    throw const FormatException();
  }
  return text;
}

void _blocks(
  XmlElement node,
  _Sections sections, {
  required bool word,
  int depth = 0,
}) {
  if (depth > 96) throw const FormatException();
  final name = node.name.local;
  if (name == 'del' || name == 'deletion' || name == 'annotation') return;
  if (name == 'p' || !word && name == 'h') {
    final buffer = StringBuffer();
    _inline(node, buffer, word: word, depth: depth);
    sections.add(buffer.toString());
    return;
  }
  if (name == (word ? 'tr' : 'table-row')) {
    final cells = <String>[];
    for (final cell in node.childElements.where(
      (element) => element.name.local == (word ? 'tc' : 'table-cell'),
    )) {
      final content = _Sections();
      _blocks(cell, content, word: word, depth: depth + 1);
      cells.add(
        content
            .finish()
            .map((page) => page.text.replaceAll('\n', ' '))
            .join(' '),
      );
    }
    sections.add(cells.join(' · '));
    return;
  }
  for (final child in node.childElements) {
    _blocks(child, sections, word: word, depth: depth + 1);
  }
}

void _inline(
  XmlNode node,
  StringBuffer out, {
  required bool word,
  required int depth,
}) {
  if (depth > 96 || out.length > 3000000) throw const FormatException();
  if (node is XmlText) {
    if (!word) out.write(node.value);
    return;
  }
  if (node is! XmlElement) return;
  final name = node.name.local;
  switch (name) {
    case 't' when word:
      out.write(node.innerText);
      return;
    case 'tab':
      out.write('\t');
      return;
    case 'br' || 'cr' || 'line-break':
      out.writeln();
      return;
    case 's' when !word:
      final count = node.attributes
          .where((attr) => attr.name.local == 'c')
          .firstOrNull
          ?.value;
      out.write(' ' * (int.tryParse(count ?? '1') ?? 1).clamp(1, 1000));
      return;
    case 'del' || 'deletion' || 'annotation' || 'pPr' || 'rPr':
      return;
  }
  for (final child in node.children) {
    _inline(child, out, word: word, depth: depth + 1);
  }
}

final class _Sections {
  final _pages = <CircularPage>[];
  final _current = StringBuffer();
  var _total = 0;

  void add(String value) {
    final text = value.trim();
    if (text.isEmpty) return;
    _total += text.length + 2;
    if (_total > 3000000) throw const FormatException();
    if (_current.isNotEmpty && _current.length + text.length > 16000) _flush();
    if (_current.isNotEmpty) _current.write('\n\n');
    _current.write(text);
  }

  List<CircularPage> finish() {
    _flush();
    return _pages;
  }

  void _flush() {
    if (_current.isEmpty) return;
    _pages.add(
      CircularPage(number: _pages.length + 1, text: _current.toString()),
    );
    _current.clear();
  }
}
