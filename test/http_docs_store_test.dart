import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:numberinbox_docs/numberinbox_docs.dart';

import 'fake_server.dart';

const letter = DocFile(id: 'f', accountId: 'b', name: 'Letter.docx');
const trips = DocFile(id: 't', accountId: 'b', name: 'Trips', isFolder: true);

void main() {
  group('list', () {
    test('asks for the top, and for one folder', () async {
      final server = FakeServer();
      await server.store.list();
      expect(server.calls.single.$1, 'FileNode/query');
      expect(server.calls.single.$2, {
        'accountId': 'b',
        'filter': {'isTopLevel': true},
      });
      server.calls.clear();
      await server.store.list(trips);
      expect(server.calls.single.$2, {
        'accountId': 'b',
        'filter': {'parentId': 't'},
      });
    });

    test('folders come first, then files by name, whatever the case', () async {
      final server = FakeServer(
        nodes: [
          node('1', 'b.docx'),
          node('2', 'Zoo', folder: true),
          node('3', 'A.docx'),
          node('4', 'attic', folder: true),
          node('5', 'C.docx'),
        ],
      );
      final files = await server.store.list();
      expect(
        [for (final file in files) file.name],
        ['attic', 'Zoo', 'A.docx', 'b.docx', 'C.docx'],
      );
      expect([for (final file in files) file.isFolder].take(3), [
        true,
        true,
        false,
      ]);
      expect(files.last.accountId, 'b');
      expect(files.last.modified, DateTime.utc(2027, 1, 1, 12, 15, 3));
    });

    test('asks for no more than 500 files at a time', () async {
      final server = FakeServer(
        nodes: [for (var i = 0; i < 1001; i++) node('n$i', 'File $i')],
      );
      expect(await server.store.list(), hasLength(1001));
      expect(
        [
          for (final (method, args) in server.calls)
            if (method == 'FileNode/get') (args['ids'] as List).length,
        ],
        [500, 500, 1],
      );
    });

    test('links to other places are left out', () async {
      final server = FakeServer(
        nodes: [
          {...node('1', 'Shortcut'), '@type': 'SymLink'},
        ],
      );
      expect(await server.store.list(), isEmpty);
    });
  });

  group('the contract of the documents service', () {
    final contract =
        jsonDecode(File('test/app-api.json').readAsStringSync()) as Map;

    Future<void> follows(
      String call,
      Future<OpenedDocument> Function(DocsStore store) send,
    ) async {
      final expected = contract['calls'][call] as Map;
      final server = FakeServer();
      final document = await send(server.store);
      final sent = server.requests.last;
      expect(sent.method, expected['method']);
      expect('${sent.uri}', 'https://office.test${expected['path']}');
      expect(server.body.keys, unorderedEquals(expected['request'] as List));
      expect(opened.keys, unorderedEquals(expected['response'] as List));
      expect('${document.editorUrl}', opened['editorUrl']);
      expect(document.accessToken, 'secret-token');
      expect(document.expires.millisecondsSinceEpoch, 1798741038416);
      expect(document.readOnly, isFalse);
    }

    test('open', () => follows('open', (store) => store.open(letter)));

    test('create', () async {
      await follows('create', (store) => store.create(DocType.docx, 'Letter'));
      expect([
        for (final type in DocType.values) type.name,
      ], contract['calls']['create']['types']);
    });

    test('a new document goes where it was asked for', () async {
      final server = FakeServer();
      await server.store.create(DocType.xlsx, 'Costs', trips);
      expect(server.body, {
        'accountId': 'b',
        'parentId': 't',
        'name': 'Costs',
        'type': 'xlsx',
      });
      final talk = await server.store.create(DocType.pptx, 'Talk');
      expect((talk.file.id, talk.file.name), ('f', 'Talk.pptx'));
      final named = await server.store.create(DocType.pptx, 'Talk.PPTX');
      expect(named.file.name, 'Talk.PPTX');
      expect(server.body['parentId'], isNull);
    });

    const problems = {
      'invalid_request': DocsProblem.badName,
      'unauthorized': DocsProblem.signedOut,
      'read_only': DocsProblem.readOnly,
      'not_found': DocsProblem.notFound,
      'name_taken': DocsProblem.nameTaken,
      'too_large': DocsProblem.tooLarge,
      'unsupported_type': DocsProblem.unsupported,
      'upstream_unavailable': DocsProblem.unavailable,
    };
    test('every error is told apart', () async {
      final errors = (contract['errors'] as Map).cast<String, int>();
      expect(problems.keys, unorderedEquals(errors.keys));
      for (final MapEntry(key: code, value: status) in errors.entries) {
        final server = FakeServer()
          ..status = status
          ..answer = {'error': code, 'message': ''};
        await expectLater(
          server.store.create(DocType.docx, 'x'),
          fails(problems[code]!),
          reason: code,
        );
      }
    });
  });

  group('the login', () {
    test('goes to our two servers only, whatever they answer', () async {
      final server = FakeServer(nodes: [node('1', 'a')]);
      await server.store.list();
      await server.store.open(letter);
      for (final request in server.requests) {
        expect(request.uri.host, anyOf('jmap.test', 'office.test'));
        expect(request.headers['Authorization'], 'Basic me');
        expect(request.followRedirects, isFalse);
      }
    });

    test('an editor at another address is refused', () async {
      for (final url in [
        'https://evil.test/cool.html',
        'http://office.test/cool.html',
        'https://office.test:444/cool.html',
        'https://office.test@evil.test/cool.html',
      ]) {
        final server = FakeServer()..answer = {...opened, 'editorUrl': url};
        await expectLater(
          server.store.open(letter),
          fails(DocsProblem.unavailable),
          reason: url,
        );
      }
    });

    test('no failure shows the login or the token', () async {
      final server = FakeServer()..offline = true;
      try {
        await server.store.list();
        fail('no failure');
      } catch (error) {
        expect('$error', 'DocsFailure(offline)');
      }
    });
  });

  group('failures', () {
    test('without a network', () {
      final server = FakeServer()..offline = true;
      expect(server.store.list(), fails(DocsProblem.offline));
    });

    test('a login that no longer works', () {
      final server = FakeServer()..failing['/jmap/session'] = 401;
      expect(server.store.list(), fails(DocsProblem.signedOut));
    });

    test('a mail server in trouble, then well again', () async {
      final server = FakeServer()..failing['/jmap/session'] = 503;
      await expectLater(server.store.list(), fails(DocsProblem.unavailable));
      server.failing.clear();
      expect(await server.store.list(), isEmpty);
    });

    test('a refusal inside an answer', () {
      final server = FakeServer()..jmapError = {'type': 'serverFail'};
      expect(server.store.list(), fails(DocsProblem.unavailable));
    });

    test('a folder that is gone', () {
      final server = FakeServer()..jmapError = {'type': 'notFound'};
      expect(server.store.list(trips), fails(DocsProblem.notFound));
    });

    test('an answer that is not ours', () {
      final server = FakeServer()..answer = {'hello': 'there'};
      expect(server.store.open(letter), fails(DocsProblem.unavailable));
    });
  });
}
