import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:numberinbox_docs/numberinbox_docs.dart';

import 'fake_server.dart';

const letter = DocFile(id: 'f', accountId: 'b', name: 'Letter.docx');
const trips = DocFile(id: 't', accountId: 'b', name: 'Trips', isFolder: true);

Map<String, Object?> lastSet(FakeServer server) =>
    server.calls.lastWhere((call) => call.$1 == 'FileNode/set').$2;

void main() {
  test('a new folder is made where asked', () async {
    final server = FakeServer();
    final made = await server.store.createFolder('Plans', trips);
    expect((made.id, made.name, made.isFolder), ('new', 'Plans', true));
    expect(lastSet(server), {
      'accountId': 'b',
      'create': {
        'new': {'@type': 'Directory', 'name': 'Plans', 'parentId': 't'},
      },
    });
  });

  test('rename and move change only that', () async {
    final server = FakeServer();
    await server.store.rename(letter, 'Note.docx');
    expect(lastSet(server)['update'], {
      'f': {'name': 'Note.docx'},
    });
    await server.store.move(letter, trips);
    expect(lastSet(server)['update'], {
      'f': {'parentId': 't'},
    });
    await server.store.move(letter, null);
    expect(lastSet(server)['update'], {
      'f': {'parentId': null},
    });
  });

  test('delete takes what is in a folder with it', () async {
    final server = FakeServer();
    await server.store.delete(trips);
    expect(lastSet(server), {
      'accountId': 'b',
      'destroy': ['t'],
      'onDestroyRemoveChildren': true,
    });
  });

  test('why a change was refused is said', () async {
    for (final (why, problem) in [
      ('alreadyExists', DocsProblem.nameTaken),
      ('forbidden', DocsProblem.readOnly),
      ('notFound', DocsProblem.notFound),
      ('overQuota', DocsProblem.storageFull),
      ('tooLarge', DocsProblem.tooLarge),
      ('invalidProperties', DocsProblem.badName),
      ('serverFail', DocsProblem.unavailable),
    ]) {
      final server = FakeServer();
      server.refusals
        ..['create'] = why
        ..['update'] = why
        ..['destroy'] = why;
      await expectLater(server.store.createFolder('x'), fails(problem));
      await expectLater(server.store.rename(letter, 'x'), fails(problem));
      await expectLater(server.store.delete(letter), fails(problem));
    }
  });

  test('a file of the phone is sent and put where asked', () async {
    final server = FakeServer();
    final progress = <double>[];
    await server.store.upload(
      'photo.jpg',
      Stream.value(utf8.encode('pixels')),
      6,
      folder: trips,
      onProgress: progress.add,
    );
    final sending = server.requests.firstWhere(
      (r) => r.uri.path == '/jmap/upload/b/',
    );
    expect(sending.uri.host, 'jmap.test');
    expect(sending.headers['Authorization'], 'Basic me');
    expect(utf8.decode(server.sent), 'pixels');
    expect(progress.last, 1);
    expect(lastSet(server)['create'], {
      'new': {
        '@type': 'File',
        'name': 'photo.jpg',
        'parentId': 't',
        'blobId': 'blob',
      },
    });
  });

  test('a file over the limit is not sent', () async {
    final server = FakeServer();
    await expectLater(
      server.store.upload('film.mp4', const Stream.empty(), 101),
      fails(DocsProblem.tooLarge),
    );
    expect(
      server.requests.where((r) => r.uri.path.contains('upload')),
      isEmpty,
    );
  });

  test('a stopped upload creates nothing', () async {
    final server = FakeServer();
    final stop = UploadStop()..stop();
    await expectLater(
      server.store.upload('a.txt', Stream.value([1]), 1, stop: stop),
      fails(DocsProblem.stopped),
    );
    expect(server.calls.where((c) => c.$1 == 'FileNode/set'), isEmpty);
  });

  test('a file is downloaded by its content', () async {
    final server = FakeServer(
      nodes: [
        {...node('f', 'Letter.docx'), 'blobId': 'x1'},
      ],
    );
    final bytes = await server.store.download(letter);
    expect(utf8.decode(bytes), 'the content');
    final asked = server.requests.last;
    expect(asked.uri.host, 'jmap.test');
    expect(asked.uri.path, '/jmap/download/b/x1/Letter.docx');
    expect(asked.headers['Authorization'], 'Basic me');
  });

  test('what may be done comes from the folder one is in', () async {
    final server = FakeServer(
      nodes: [
        node('1', 'note.txt'),
        {
          ...node('2', 'Sub', folder: true),
          'myRights': {'mayRead': true, 'mayModifyContent': true},
        },
      ],
    );
    final own = await server.store.list();
    expect(own.map((f) => f.rights.delete), [true, true]);

    const shared = DocFile(
      id: 's',
      accountId: 'o',
      name: 'Shared',
      isFolder: true,
      rights: Rights(add: true),
    );
    server.others['o'] = ('+12125550101@numberinbox.com', server.nodes);
    final theirs = await server.store.list(shared);
    final sub = theirs.firstWhere((f) => f.isFolder);
    expect(sub.rights.change, isTrue);
    expect(sub.rights.delete, isFalse);
    final note = theirs.firstWhere((f) => !f.isFolder);
    expect(note.rights.add, isTrue);
    expect(note.rights.rename, isFalse);
  });

  test(
    'left over sharing helpers are not shown, and old ones removed',
    () async {
      final server = FakeServer(
        nodes: [
          {
            ...node('1', '.share-abc', folder: true),
            'modified': '2020-01-01T00:00:00Z',
          },
          node('2', 'Trips', folder: true),
        ],
      );
      expect((await server.store.list()).map((f) => f.name), ['Trips']);
      expect(lastSet(server)['destroy'], ['1']);
    },
  );
}
