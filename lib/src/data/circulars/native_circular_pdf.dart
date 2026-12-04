import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../domain/circulars/circular.dart';

final class NativeCircularPdf implements CircularPdfEngine {
  const NativeCircularPdf({
    MethodChannel channel = const MethodChannel('diarioup/circular_pdf'),
  }) : _channel = channel;
  final MethodChannel _channel;
  @override
  Future<List<CircularPage>> extract(Uint8List bytes) async {
    final raw = await _channel.invokeListMethod<Object?>('extract', {
      'bytes': bytes,
    });
    if (raw == null) {
      throw const FormatException('Estrazione PDF non disponibile.');
    }
    return [
      for (final value in raw)
        (() {
          final page = value! as Map<Object?, Object?>;
          return CircularPage(
            number: page['number']! as int,
            text: page['text']! as String,
            ocr: page['ocr'] == true,
          );
        })(),
    ];
  }

  @override
  Future<Uint8List> render(Uint8List bytes, int page) async {
    final image = await _channel.invokeMethod<Uint8List>('render', {
      'bytes': bytes,
      'page': page,
    });
    if (image == null) throw StateError('Pagina PDF non disponibile.');
    return image;
  }

  @override
  Future<CircularPage> recognizeImage(Uint8List bytes) async {
    final text = await _channel.invokeMethod<String>('recognizeImage', {
      'bytes': bytes,
    });
    return CircularPage(number: 1, text: text ?? '', ocr: true);
  }

  @override
  Future<Uint8List> previewImage(Uint8List bytes) async {
    final preview = await _channel.invokeMethod<Uint8List>('previewImage', {
      'bytes': bytes,
    });
    if (preview == null) throw StateError('Anteprima non disponibile.');
    return preview;
  }

  @override
  Future<void> clearTemporaryFiles() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      await _channel.invokeMethod<void>('clearTemporaryFiles');
    }
  }

  @override
  Future<bool> saveCopy(Uint8List bytes, String name) async =>
      await _channel.invokeMethod<bool>('save', {
        'bytes': bytes,
        'name': name,
      }) ??
      false;
}
