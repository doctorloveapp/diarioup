import 'dart:convert';
import 'dart:typed_data';

import '../../domain/circulars/circular.dart';

bool isCircularAttachmentPayload(
  Uint8List bytes,
  CircularAttachmentFormat? format,
) {
  if (bytes.isEmpty) return false;
  final prefix = ascii
      .decode(bytes.take(96).toList(), allowInvalid: true)
      .trimLeft()
      .toLowerCase();
  if (prefix.startsWith('<html') || prefix.startsWith('<!doctype html')) {
    return false;
  }
  bool startsWith(List<int> signature) =>
      bytes.length >= signature.length &&
      signature.indexed.every((part) => bytes[part.$1] == part.$2);

  return switch (format) {
    CircularAttachmentFormat.pdf =>
      bytes.length >= 8 &&
          startsWith(const [37, 80, 68, 70, 45]) &&
          ascii
              .decode(
                Uint8List.sublistView(
                  bytes,
                  bytes.length > 2048 ? bytes.length - 2048 : 0,
                ),
                allowInvalid: true,
              )
              .contains('%%EOF'),
    CircularAttachmentFormat.xlsx ||
    CircularAttachmentFormat.docx ||
    CircularAttachmentFormat.odt ||
    CircularAttachmentFormat.zip => startsWith(const [80, 75, 3, 4]),
    CircularAttachmentFormat.jpeg => startsWith(const [255, 216, 255]),
    CircularAttachmentFormat.png => startsWith(const [
      137,
      80,
      78,
      71,
      13,
      10,
      26,
      10,
    ]),
    CircularAttachmentFormat.txt ||
    CircularAttachmentFormat.csv ||
    null => true,
  };
}
