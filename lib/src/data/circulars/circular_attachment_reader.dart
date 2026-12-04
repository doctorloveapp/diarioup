import 'dart:isolate';
import 'dart:typed_data';

import '../../domain/circulars/circular.dart';
import 'circular_archive.dart';
import 'circular_document_reader.dart';
import 'circular_payload.dart';
import 'circular_workbook_reader.dart';

Future<List<CircularPage>> extractCircularAttachment(
  Uint8List bytes,
  CircularAttachmentFormat? format,
  CircularPdfEngine pdf,
) async => switch (format) {
  CircularAttachmentFormat.pdf => pdf.extract(bytes),
  CircularAttachmentFormat.jpeg ||
  CircularAttachmentFormat.png => [await pdf.recognizeImage(bytes)],
  CircularAttachmentFormat.xlsx => [
    for (final (index, sheet) in (await readCircularWorkbook(bytes)).indexed)
      CircularPage(
        number: index + 1,
        text: [
          sheet.name,
          for (final row in sheet.rows) row.cells.values.join(' · '),
        ].join('\n'),
      ),
  ],
  CircularAttachmentFormat.docx ||
  CircularAttachmentFormat.odt ||
  CircularAttachmentFormat.txt ||
  CircularAttachmentFormat.csv => readCircularDocument(bytes, format!),
  CircularAttachmentFormat.zip => _readZip(bytes, pdf),
  null => const [],
};

typedef _Entry = ({
  String name,
  CircularAttachmentFormat? format,
  Uint8List? bytes,
});

List<_Entry> _zipEntries(Uint8List bytes) {
  final archive = CircularArchive(bytes);
  final entries = <_Entry>[];
  for (final path in archive.names) {
    final parts = path.replaceAll('\\', '/').split('/');
    final name = parts.last;
    if (name.isEmpty || name.startsWith('.') || parts.first == '__MACOSX') {
      continue;
    }
    if (entries.length >= 100) throw const FormatException();
    final format = CircularAttachmentFormat.fromName(name);
    Uint8List? content;
    if (format != null && format != CircularAttachmentFormat.zip) {
      try {
        content = archive.read(path);
      } on FormatException {
        // A protected or oversized entry still appears in the manifest.
      }
    }
    entries.add((name: name, format: format, bytes: content));
  }
  return entries;
}

Future<List<CircularPage>> _readZip(
  Uint8List bytes,
  CircularPdfEngine pdf,
) async {
  final entries = await Isolate.run(() => _zipEntries(bytes));
  final sections = <CircularPage>[];
  var remaining = 3000000;
  for (final (index, entry) in entries.indexed) {
    List<CircularPage> pages = const [];
    final content = entry.bytes;
    if (content != null &&
        remaining > 0 &&
        isCircularAttachmentPayload(content, entry.format)) {
      try {
        pages = await extractCircularAttachment(content, entry.format, pdf);
      } on Object {
        // Independent entries should still be searchable after one unreadable file.
      }
    }
    final text = pages.map((page) => page.text).join('\n\n');
    final readable = text.length <= remaining ? text : '';
    remaining -= readable.length;
    sections.add(
      CircularPage(
        number: index + 1,
        label: entry.name,
        text: readable,
        ocr: pages.any((page) => page.ocr),
      ),
    );
  }
  return sections;
}
