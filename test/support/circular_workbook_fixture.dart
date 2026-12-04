import 'dart:typed_data';

import 'package:archive/archive.dart';

Uint8List circularWorkbookFixture() {
  const ns = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  const relationships =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  final archive = Archive();
  for (final entry in {
    'xl/workbook.xml':
        '''
<workbook xmlns="$ns" xmlns:r="$relationships"><sheets>
<sheet name="Quote" sheetId="1" r:id="rId1"/>
<sheet name="Orari" sheetId="2" r:id="rId2"/>
</sheets></workbook>''',
    'xl/_rels/workbook.xml.rels':
        '''
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="$relationships/worksheet" Target="worksheets/sheet1.xml"/>
<Relationship Id="rId2" Type="$relationships/worksheet" Target="/xl/worksheets/sheet2.xml"/>
<Relationship Id="rId3" Type="$relationships/sharedStrings" Target="sharedStrings.xml"/>
<Relationship Id="rId4" Type="$relationships/styles" Target="styles.xml"/>
</Relationships>''',
    'xl/sharedStrings.xml':
        '<sst xmlns="$ns"><si><r><t>Pagamento quota</t></r><r><t> laboratorio</t></r></si></sst>',
    'xl/styles.xml':
        '<styleSheet xmlns="$ns"><cellXfs><xf numFmtId="0"/><xf numFmtId="14"/></cellXfs></styleSheet>',
    'xl/worksheets/sheet1.xml':
        '''
<worksheet xmlns="$ns"><sheetData>
<row r="3"><c r="A3" t="s"><v>0</v></c><c r="C3" t="inlineStr"><is><t>Materiale didattico</t></is></c>
<c r="D3" s="1"><v>46372</v></c></row></sheetData></worksheet>''',
    'xl/worksheets/sheet2.xml':
        '''
<worksheet xmlns="$ns"><sheetData><row r="1">
<c r="B1"><f>2+3</f><v>5</v></c><c r="C1" t="b"><v>1</v></c>
</row></sheetData></worksheet>''',
  }.entries) {
    archive.addFile(ArchiveFile.string(entry.key, entry.value));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}
