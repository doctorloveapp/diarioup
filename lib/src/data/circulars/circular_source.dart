import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import '../../domain/circulars/circular.dart';
import '../../domain/errors/didup_failure.dart';
import '../client/didup_client.dart';
import 'circular_analysis.dart';

abstract interface class CircularSource {
  Future<List<Circular>> fetch(String profileId, bool studentBoard);
  Future<Uint8List> download(
    String profileId,
    Circular circular,
    CircularAttachment attachment,
    CancelToken token,
  );
}

final class DidupCircularSource implements CircularSource {
  const DidupCircularSource(this.client);
  final DidupClient client;
  @override
  Future<List<Circular>> fetch(String profileId, bool studentBoard) async {
    final response = await client.readCirculars(
      profileId: profileId,
      studentBoard: studentBoard,
    );
    final data = response['data'];
    final rows = data is Map<String, Object?>
        ? data[studentBoard ? 'bachecaAlunno' : 'bacheca']
        : null;
    if (rows is! List<Object?>) throw const InvalidPayloadFailure();
    final result = <Circular>[];
    for (final row in rows) {
      if (row is! Map<String, Object?> ||
          row['pk'] is! String ||
          (row['pk']! as String).isEmpty) {
        throw const InvalidPayloadFailure();
      }
      final pk = row['pk']! as String;
      final id = '${studentBoard ? 'student' : 'board'}:$pk';
      final removed = row['operazione'] == 'D';
      if (removed) {
        result.add(
          Circular(id: id, title: '', body: '', revision: '', deleted: true),
        );
        continue;
      }
      final message = row['messaggio'];
      if (message is! String) throw const InvalidPayloadFailure();
      final body = circularPlainText(message);
      final number = RegExp(
        r'\bcircolare\s+(?:n\.?\s*|numero\s+)?(\d+(?:[/\-]\d+)?)\b',
        caseSensitive: false,
      ).firstMatch(body)?[1];
      final title = body
          .split('\n')
          .firstWhere(
            (line) => line.trim().isNotEmpty,
            orElse: () => 'Comunicazione scolastica',
          );
      final category = row['categoria'] is String
          ? row['categoria']! as String
          : null;
      final revision = circularHash(
        jsonEncode([
          pk,
          message,
          category,
          row['datEvento'],
          row['data'],
          row['dataScadenza'],
        ]),
      );
      final attachments = <CircularAttachment>[];
      if (studentBoard &&
          row['nomeFile'] is String &&
          (row['nomeFile']! as String).isNotEmpty) {
        attachments.add(
          CircularAttachment(
            id: pk,
            name: row['nomeFile']! as String,
            revision: revision,
          ),
        );
      } else if (!studentBoard) {
        final files = row['listaAllegati'];
        if (files is! List<Object?>) throw const InvalidPayloadFailure();
        for (final file in files) {
          if (file is! Map<String, Object?> ||
              file['pk'] is! String ||
              file['nomeFile'] is! String) {
            throw const InvalidPayloadFailure();
          }
          attachments.add(
            CircularAttachment(
              id: file['pk']! as String,
              name: file['nomeFile']! as String,
              revision: circularHash(
                '$revision|${file['pk']}|${file['nomeFile']}',
              ),
            ),
          );
        }
      }
      result.add(
        Circular(
          id: id,
          title: title.length > 180 ? '${title.substring(0, 177)}…' : title,
          body: body,
          number: number,
          revision: revision,
          category: category,
          publishedAt: row['data'] is String
              ? parseCircularDate(row['data']! as String)
              : null,
          studentBoard: studentBoard,
          attachments: attachments,
          officialReadRequested: row['pvRichiesta'] == true,
          officialAdhesionRequested: row['adRichiesta'] == true,
        ),
      );
    }
    return result;
  }

  @override
  Future<Uint8List> download(
    String profileId,
    Circular circular,
    CircularAttachment attachment,
    CancelToken token,
  ) => client.downloadCircularAttachment(
    profileId: profileId,
    attachmentId: attachment.id,
    studentBoard: circular.studentBoard,
    format: attachment.format ?? (throw const InvalidPayloadFailure()),
    cancelToken: token,
  );
}
