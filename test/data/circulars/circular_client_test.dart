import 'dart:convert';
import 'package:diarioup/diarioup.dart';
import 'package:diarioup/src/data/circulars/circular_source.dart';
import 'package:diarioup/src/domain/circulars/circular.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../support/fakes.dart';
import '../../support/circular_workbook_fixture.dart';

void main() {
  test(
    'scarica un allegato XLSX dalla stessa API senza credenziali sul file',
    () async {
      final workbook = circularWorkbookFixture();
      final adapter = ScriptedAdapter((request) {
        if (request.method == 'POST') {
          expect(
            request.uri.path,
            '/famiglia/api/famiglia/downloadallegatobachecaalunno',
          );
          expect(request.data, {'uid': 'sheet', 'pkScheda': 'profile-1'});
          return jsonResponse(200, {
            'success': true,
            'url': 'https://www.portaleargo.it/prospetto.xlsx',
          });
        }
        expect(
          request.headers.keys.map((header) => header.toLowerCase()),
          isNot(contains('authorization')),
        );
        expect(
          request.headers.keys.map((header) => header.toLowerCase()),
          isNot(contains('cookie')),
        );
        return ResponseBody.fromBytes(workbook, 200);
      });
      final network = DidupNetworkClient.create(
        config: testProtocolConfig(),
        dio: Dio()..httpClientAdapter = adapter,
      );
      addTearDown(network.dio.close);
      final client = DidupClient(
        networkClient: network,
        sessionStore: MemorySessionStore(
          testSession(expiresAt: DateTime.utc(2030)),
        ),
      );
      final bytes = await client.downloadCircularAttachment(
        profileId: 'profile-1',
        attachmentId: 'sheet',
        studentBoard: true,
        format: CircularAttachmentFormat.xlsx,
      );
      expect(bytes, orderedEquals(workbook));
    },
  );

  test(
    'storici separati, allegati multipli e nessuna conferma ufficiale',
    () async {
      final adapter = ScriptedAdapter((request) {
        expect(request.method, 'POST');
        expect(request.data, {'pkScheda': 'profile-1'});
        final student = request.uri.path.endsWith('storicobachecaalunno');
        expect(
          request.uri.path,
          student
              ? '/famiglia/api/famiglia/storicobachecaalunno'
              : '/famiglia/api/famiglia/storicobacheca',
        );
        return jsonResponse(200, {
          'success': true,
          'data': {
            if (student)
              'bachecaAlunno': <Object?>[]
            else
              'bacheca': [
                {
                  'pk': 'a',
                  'messaggio': 'Circolare n. 12<br>Avviso sintetico',
                  'categoria': 'Didattica',
                  'data': '2026-12-03',
                  'datEvento': '2026-12-03',
                  'pvRichiesta': true,
                  'adRichiesta': true,
                  'listaAllegati': [
                    {'pk': 'file1', 'nomeFile': 'uno.pdf'},
                    {'pk': 'file2', 'nomeFile': 'due.pdf'},
                  ],
                },
                {
                  'pk': 'b',
                  'messaggio': 'Senza allegati',
                  'data': '2026-12-02',
                  'listaAllegati': <Object?>[],
                },
                {'pk': 'c', 'operazione': 'D'},
              ],
          },
        });
      });
      final network = DidupNetworkClient.create(
        config: testProtocolConfig(),
        dio: Dio()..httpClientAdapter = adapter,
      );
      addTearDown(network.dio.close);
      final source = DidupCircularSource(
        DidupClient(
          networkClient: network,
          sessionStore: MemorySessionStore(
            testSession(expiresAt: DateTime.utc(2030)),
          ),
        ),
      );
      final records = await source.fetch('profile-1', false);
      expect(records.first.number, '12');
      expect(records.first.attachments.length, 2);
      expect(records.first.officialReadRequested, isTrue);
      expect(records[1].attachments, isEmpty);
      expect(records.last.deleted, isTrue);
      expect(await source.fetch('profile-1', true), isEmpty);
      expect(adapter.requests.length, 2);
      expect(
        adapter.requests.any(
          (r) => RegExp('presavisione|presadesione').hasMatch(r.uri.path),
        ),
        isFalse,
      );
    },
  );

  test(
    'link scaduto rinnovato, byte completi e nessun bearer o cookie nel download',
    () async {
      var resolved = 0;
      var downloaded = 0;
      final bytes = utf8.encode(
        '%PDF-1.4\n% synthetic transport fixture\n%%EOF',
      );
      final adapter = ScriptedAdapter((request) {
        if (request.method == 'POST') {
          resolved++;
          expect(
            request.uri.path,
            '/famiglia/api/famiglia/downloadallegatobacheca',
          );
          expect(request.data, {'uid': 'file'});
          return jsonResponse(200, {
            'success': true,
            'url':
                'https://www.portaleargo.it/original.pdf?temporary=synthetic',
          });
        }
        downloaded++;
        expect(
          request.headers.keys.map((k) => k.toLowerCase()),
          isNot(contains('authorization')),
        );
        expect(
          request.headers.keys.map((k) => k.toLowerCase()),
          isNot(contains('cookie')),
        );
        return downloaded == 1
            ? ResponseBody.fromBytes([], 403)
            : ResponseBody.fromBytes(
                bytes,
                200,
                headers: {
                  'content-length': ['${bytes.length}'],
                  'content-type': ['application/pdf'],
                },
              );
      });
      final network = DidupNetworkClient.create(
        config: testProtocolConfig(),
        dio: Dio()..httpClientAdapter = adapter,
      );
      addTearDown(network.dio.close);
      final client = DidupClient(
        networkClient: network,
        sessionStore: MemorySessionStore(
          testSession(expiresAt: DateTime.utc(2030)),
        ),
      );
      expect(
        await client.downloadCircularAttachment(
          profileId: 'profile-1',
          attachmentId: 'file',
          studentBoard: false,
          format: CircularAttachmentFormat.pdf,
        ),
        bytes,
      );
      expect(resolved, 2);
      expect(downloaded, 2);
    },
  );

  test('rifiuta HTML, file troncati e PDF oltre il limite', () async {
    for (final response in [
      ResponseBody.fromString('<html>login</html>', 200),
      ResponseBody.fromString('%PDF-1.4 truncated', 200),
      ResponseBody.fromString(
        '%PDF-1.4\n%%EOF',
        200,
        headers: {
          'content-length': ['20971521'],
        },
      ),
    ]) {
      final adapter = ScriptedAdapter(
        (request) => request.method == 'POST'
            ? jsonResponse(200, {
                'success': true,
                'url': 'https://www.portaleargo.it/file.pdf',
              })
            : response,
      );
      final network = DidupNetworkClient.create(
        config: testProtocolConfig(),
        dio: Dio()..httpClientAdapter = adapter,
      );
      addTearDown(network.dio.close);
      await expectLater(
        DidupClient(
          networkClient: network,
          sessionStore: MemorySessionStore(
            testSession(expiresAt: DateTime.utc(2030)),
          ),
        ).downloadCircularAttachment(
          profileId: 'profile-1',
          attachmentId: 'file',
          studentBoard: false,
          format: CircularAttachmentFormat.pdf,
        ),
        throwsA(isA<InvalidPayloadFailure>()),
      );
    }
  });

  test(
    'host non autorizzato e redirect esterno bloccati senza richieste aggiuntive',
    () async {
      for (final redirect in [false, true]) {
        final adapter = ScriptedAdapter((request) {
          if (request.method == 'POST') {
            return jsonResponse(200, {
              'success': true,
              'url': redirect
                  ? 'https://www.portaleargo.it/file.pdf'
                  : 'https://example.invalid/file.pdf',
            });
          }
          return ResponseBody.fromBytes(
            [],
            302,
            headers: {
              'location': ['https://example.invalid/file.pdf'],
            },
          );
        });
        final network = DidupNetworkClient.create(
          config: testProtocolConfig(),
          dio: Dio()..httpClientAdapter = adapter,
        );
        addTearDown(network.dio.close);
        await expectLater(
          DidupClient(
            networkClient: network,
            sessionStore: MemorySessionStore(
              testSession(expiresAt: DateTime.utc(2030)),
            ),
          ).downloadCircularAttachment(
            profileId: 'profile-1',
            attachmentId: 'file',
            studentBoard: false,
            format: CircularAttachmentFormat.pdf,
          ),
          throwsA(isA<CompatibilityFailure>()),
        );
        expect(adapter.requests.length, redirect ? 2 : 1);
      }
    },
  );
}
