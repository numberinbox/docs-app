import 'package:flutter_test/flutter_test.dart';
import 'package:numberinbox_docs/numberinbox_docs.dart';

import 'fake_server.dart';

const trips = DocFile(id: 't', accountId: 'b', name: 'Trips', isFolder: true);
const friend = '+12125550101';

Map<String, Object?> rights({bool read = true, bool edit = false}) => {
  'mayRead': read,
  'mayAddChildren': edit,
  'mayRename': edit,
  'mayModifyContent': edit,
};

List<Map<String, Object?>> sets(FakeServer server) => [
  for (final (method, args) in server.calls)
    if (method == 'FileNode/set') args,
];

void main() {
  group('share', () {
    test('looks the number up on a folder of its own, and adds only that '
        'person', () async {
      final server = FakeServer();
      await server.store.share(trips, friend, ShareLevel.edit);

      final helper = (sets(server).first['create'] as Map)['new'] as Map;
      expect(helper['name'], startsWith('.share-'));
      expect(helper['parentId'], isNull);

      final acl = server.requests.singleWhere((r) => r.method == 'ACL');
      expect(acl.uri.host, 'jmap.test');
      expect(
        acl.uri.toString(),
        startsWith(
          'https://jmap.test/dav/file/%2B12125550100%40numberinbox.com/.share-',
        ),
      );
      expect(acl.headers['Authorization'], 'Basic me');
      expect(
        String.fromCharCodes(server.sent),
        contains('/dav/pal/%2B12125550101%40numberinbox.com/'),
      );

      // The helper goes away before anyone else can see it used.
      expect(sets(server)[1]['destroy'], ['new']);
      // No delete right: it would allow deleting the folder itself.
      expect(sets(server).last['update'], {
        't': {'shareWith/c': rights(edit: true)},
      });
    });

    test('view gives reading only', () async {
      final server = FakeServer();
      await server.store.share(trips, friend, ShareLevel.view);
      expect(sets(server).last['update'], {
        't': {'shareWith/c': rights()},
      });
    });

    test('an unknown number changes nothing and leaves no helper', () async {
      final server = FakeServer()..aclStatus = 403;
      await expectLater(
        server.store.share(trips, friend, ShareLevel.view),
        fails(DocsProblem.notOnNumberInbox),
      );
      expect(sets(server).where((s) => s.containsKey('update')), isEmpty);
      expect(sets(server).last['destroy'], ['new']);
    });

    test('too many tries are said', () async {
      final server = FakeServer()..aclStatus = 429;
      await expectLater(
        server.store.share(trips, friend, ShareLevel.view),
        fails(DocsProblem.tooManyTries),
      );
      expect(sets(server).last['destroy'], ['new']);
    });

    test('a full folder says so', () async {
      final server = FakeServer()..refusals['update'] = 'invalidProperties';
      await expectLater(
        server.store.share(trips, friend, ShareLevel.view),
        fails(DocsProblem.tooManyPeople),
      );
    });

    test('your own number is not looked up', () async {
      final server = FakeServer();
      await expectLater(
        server.store.share(trips, '+12125550100', ShareLevel.view),
        fails(DocsProblem.yourself),
      );
      expect(server.calls, isEmpty);
    });
  });

  test('who has access, by the numbers this phone remembers', () async {
    final server = FakeServer(
      nodes: [
        {
          ...node('t', 'Trips', folder: true),
          'shareWith': {'c': rights(edit: true), 'd': rights()},
        },
      ],
    );
    await server.store.share(trips, friend, ShareLevel.edit);
    final people = await server.store.people(trips);
    expect(people.map((p) => (p.id, p.number, p.level)), [
      ('c', friend, ShareLevel.edit),
      ('d', null, ShareLevel.view),
    ]);
  });

  test('access is changed and taken away for one person only', () async {
    final server = FakeServer();
    await server.store.setLevel(trips, 'c', ShareLevel.view);
    expect(sets(server).last['update'], {
      't': {'shareWith/c': rights()},
    });
    await server.store.stopSharing(trips, 'c');
    expect(sets(server).last['update'], {
      't': {'shareWith/c': null},
    });
  });

  test('shared with me lists the folders others gave, by owner', () async {
    final server = FakeServer();
    server.others['o'] = (
      '+12125550101@numberinbox.com',
      [
        // Only named, as the parent of a shared folder.
        {
          ...node('p', 'private', folder: true),
          'myRights': rights(read: false),
        },
        {
          ...node('s', 'Only this', folder: true),
          'parentId': 'p',
          'myRights': rights(edit: true),
        },
        {
          ...node('i', 'Inside', folder: true),
          'parentId': 's',
          'myRights': rights(edit: true),
        },
        {...node('n', 'note.txt'), 'parentId': 's'},
      ],
    );
    final shared = await server.store.sharedWithMe();
    expect(shared.map((s) => (s.owner, s.folder.name)), [
      ('+12125550101', 'Only this'),
    ]);
    expect(shared.single.folder.accountId, 'o');
    expect(shared.single.folder.rights.add, isTrue);
    expect(shared.single.folder.rights.delete, isFalse);
    expect(shared.single.folder.rights.share, isFalse);
  });
}
