import 'dart:typed_data';

import 'package:archive/archive.dart';

Uint8List circularDocxFixture() => circularZipFixture({
  'word/document.xml': r'''
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    <w:p><w:r><w:t>Pagamento </w:t></w:r><w:r><w:t>quota laboratorio</w:t></w:r></w:p>
    <w:tbl><w:tr>
      <w:tc><w:p><w:r><w:t>Materiali</w:t></w:r></w:p></w:tc>
      <w:tc><w:p><w:r><w:t>Kit botanico</w:t></w:r></w:p></w:tc>
    </w:tr></w:tbl>
    <w:p><w:del><w:r><w:t>Testo rimosso</w:t></w:r></w:del></w:p>
  </w:body>
</w:document>''',
  'word/header1.xml': '''
<w:hdr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:p><w:r><w:t>Comunicazioni laboratorio</w:t></w:r></w:p>
</w:hdr>''',
});

Uint8List circularOdtFixture() => circularZipFixture({
  'content.xml': r'''
<office:document-content xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0"
  xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0">
  <office:body><office:text>
    <text:h>Uscita didattica</text:h>
    <text:p>Ritrovo<text:s/><text:span>in biblioteca</text:span></text:p>
  </office:text></office:body>
</office:document-content>''',
});

Uint8List circularZipFixture(Map<String, Object> files) {
  final archive = Archive();
  for (final entry in files.entries) {
    final value = entry.value;
    archive.addFile(switch (value) {
      String text => ArchiveFile.string(entry.key, text),
      Uint8List bytes => ArchiveFile.bytes(entry.key, bytes),
      _ => throw ArgumentError(),
    });
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}
