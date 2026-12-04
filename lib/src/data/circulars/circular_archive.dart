import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart'
    show InputMemoryStream, ZipDirectory, ZipFileHeader, getCrc32;
import 'package:xml/xml.dart';

/// Reads selected ZIP parts in memory and bounds both declared and actual sizes.
final class CircularArchive {
  CircularArchive(this.bytes) {
    final directory = ZipDirectory()..read(InputMemoryStream(bytes));
    if (directory.fileHeaders.length > 1024) throw const FormatException();
    for (final entry in directory.fileHeaders) {
      if (_parts.containsKey(entry.filename)) throw const FormatException();
      _parts[entry.filename] = entry;
    }
  }

  final Uint8List bytes;
  final _parts = <String, ZipFileHeader>{};
  var _expandedSize = 0;
  Iterable<String> get names => _parts.keys;

  XmlElement? xml(String? path) {
    final content = read(path);
    if (content == null) return null;
    final xml = utf8.decode(content);
    if (xml.contains('<!DOCTYPE')) throw const FormatException();
    return XmlDocument.parse(xml).rootElement;
  }

  Uint8List? read(String? path) {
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
    return content;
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
