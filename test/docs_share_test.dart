import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:numberinbox_docs/numberinbox_docs.dart';

import 'docs_manage_test.dart' show choose, shown;
import 'fake_store.dart';

const friend = '+12125550101';

Future<void> openShare(DocsTester docs) => choose(docs, 'Trips', 'Share');

void main() {
  testWidgets('a folder is shared with a contact', (tester) async {
    final docs = await shown(tester, [file('Trips', folder: true)]);
    docs.host.people = [const Person(name: 'Dana', number: friend)];
    await openShare(docs);
    expect(find.text('Only you can see this folder'), findsOneWidget);
    await docs.tap(find.text('Add people'));
    await docs.tap(find.text('Dana'));
    await docs.tap(find.text('Can edit'));
    expect(docs.store.asked, contains('share Trips $friend edit'));
  });

  testWidgets('a number can be typed, and one without a country asks', (
    tester,
  ) async {
    final docs = await shown(tester, [file('Trips', folder: true)]);
    docs.host.people = [const Person(name: 'Dana', number: '2125550101')];
    await openShare(docs);
    await docs.tap(find.text('Add people'));
    await tester.enterText(find.byType(TextField), '+1 212 555 0102');
    await tester.pumpAndSettle();
    await docs.tap(find.text('Share with +12125550102'));
    await docs.tap(find.text('Can view'));
    expect(docs.store.asked, contains('share Trips +12125550102 view'));

    await docs.tap(find.text('Add people'));
    await docs.tap(find.text('Dana'));
    await docs.tap(find.text('Can view'));
    expect(docs.store.asked, contains('share Trips +12125550101 view'));
  });

  const alex = Person(name: 'Alex', number: '2125550134');

  testWidgets('a contact saved without a country is shown by name', (
    tester,
  ) async {
    final docs = await shown(tester, [file('Trips', folder: true)]);
    docs.host.people = [alex];
    docs.store.sharedPeople['Trips'] = const [
      Share(id: 'c', number: '+12125550134', level: ShareLevel.view),
    ];
    await openShare(docs);
    expect(find.text('+12125550134'), findsOneWidget);
    await docs.tap(find.text('Add people'));
    await docs.tap(find.text('Alex'));
    await docs.tap(find.text('Can view'));
    expect(docs.host.asked, ['Alex']);
    expect(find.text('Alex'), findsOneWidget);
  });

  testWidgets('a typed number that is a contact is offered by name', (
    tester,
  ) async {
    final docs = await shown(tester, [file('Trips', folder: true)]);
    docs.host.people = [const Person(name: 'Dana', number: friend)];
    await openShare(docs);
    await docs.tap(find.text('Add people'));
    await tester.enterText(find.byType(TextField), friend);
    await tester.pumpAndSettle();
    expect(find.text('Share with Dana'), findsOneWidget);
  });

  testWidgets('without contacts a number can still be typed', (tester) async {
    final docs = await shown(tester, [file('Trips', folder: true)]);
    await openShare(docs);
    await docs.tap(find.text('Add people'));
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('who has access is shown, changed and removed', (tester) async {
    final docs = await shown(tester, [file('Trips', folder: true)]);
    docs.host.people = [const Person(name: 'Dana', number: friend)];
    docs.store.sharedPeople['Trips'] = const [
      Share(id: 'c', number: friend, level: ShareLevel.edit),
      Share(id: 'd', level: ShareLevel.view),
    ];
    await openShare(docs);
    expect(find.text('Dana'), findsOneWidget);
    expect(find.text('Someone you shared with'), findsOneWidget);
    await docs.tap(find.text('Dana'));
    await docs.tap(find.text('Can view'));
    expect(docs.store.asked, contains('level Trips c view'));
    await docs.tap(find.text('Dana'));
    await docs.tap(find.text('Remove access'));
    expect(docs.store.asked, contains('unshare Trips c'));
  });

  testWidgets('why sharing failed is said', (tester) async {
    final docs = await shown(tester, [file('Trips', folder: true)]);
    await openShare(docs);
    await docs.tap(find.text('Add people'));
    await tester.enterText(find.byType(TextField), '+12125550999');
    await tester.pumpAndSettle();
    await docs.tap(find.text('Share with +12125550999'));
    docs.store.problem = DocsProblem.notOnNumberInbox;
    await docs.tap(find.text('Can view'));
    expect(find.text('This number is not on NumberInbox yet.'), findsOneWidget);
  });

  testWidgets('a file at the top is moved into a new folder to be shared', (
    tester,
  ) async {
    final docs = await shown(tester, [file('Letter.docx')]);
    await choose(docs, 'Letter.docx', 'Share');
    expect(find.textContaining('Only folders can be shared'), findsOneWidget);
    await docs.tap(find.text('Move into a new folder'));
    await tester.enterText(find.byType(TextField), 'Letters');
    await docs.tap(find.text('Create'));
    expect(
      docs.store.asked,
      containsAllInOrder([
        'folder Letters in ',
        'move Letter.docx to Letters',
        'people Letters',
      ]),
    );
  });

  testWidgets('a file in a folder offers its folder', (tester) async {
    final docs = await shown(tester, [file('Trips', folder: true)]);
    docs.store.files['Trips'] = [file('Letter.docx')];
    await docs.tap(find.text('Trips'));
    await choose(docs, 'Letter.docx', 'Share');
    await docs.tap(find.text('Share "Trips"'));
    expect(docs.store.asked, contains('people Trips'));
  });

  testWidgets('the Share button above the editor opens the folder', (
    tester,
  ) async {
    final docs = await shown(tester, [file('Trips', folder: true)]);
    docs.store.files['Trips'] = [file('Letter.docx')];
    await docs.tap(find.text('Trips'));
    await docs.tap(find.text('Letter.docx'));
    await docs.tap(find.byTooltip('Share'));
    expect(docs.store.asked, contains('people Trips'));
  });

  testWidgets('a folder that is gone keeps nothing on the screen', (
    tester,
  ) async {
    final docs = await shown(tester, [file('Trips', folder: true)]);
    docs.store.files['Trips'] = [file('Letter.docx')];
    await docs.tap(find.text('Trips'));
    await docs.tap(find.text('Letter.docx'));
    docs.store.problem = DocsProblem.notFound;
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Letter.docx'), findsNothing);
    expect(find.byTooltip('New'), findsNothing);
    expect(
      find.text('This is no longer there, or no longer shared.'),
      findsOneWidget,
    );
  });

  testWidgets('what others shared is listed by owner', (tester) async {
    final docs = await shown(tester, []);
    docs.host.people = [const Person(name: 'Dana', number: friend)];
    docs.store.shared.add(
      SharedFolder(
        owner: friend,
        folder: file(
          'Holiday',
          folder: true,
          account: 'o',
          rights: const Rights(add: true),
        ),
      ),
    );
    docs.store.files['Holiday'] = [file('Plan.xlsx', account: 'o')];
    await docs.tap(find.text('Shared with me'));
    expect(find.text('Dana'), findsOneWidget);
    await docs.tap(find.text('Holiday'));
    expect(find.text('Plan.xlsx'), findsOneWidget);
    expect(find.byTooltip('New'), findsOneWidget);
    expect(find.byTooltip('Share'), findsNothing);
  });

  testWidgets('nothing shared says so', (tester) async {
    final docs = await shown(tester, []);
    await docs.tap(find.text('Shared with me'));
    expect(find.text('Nothing is shared with you yet'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'sharing fits a small phone with large text, ${brightness.name}',
      (tester) async {
        tester.view
          ..physicalSize = const Size(320, 568)
          ..devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 3.1;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final docs = DocsTester(tester);
        docs.store.files[''] = [
          file('A folder with a very long name', folder: true),
        ];
        docs.store.sharedPeople['A folder with a very long name'] = const [
          Share(id: 'c', number: friend, level: ShareLevel.edit),
        ];
        docs.host.people = [
          const Person(name: 'A contact with a very long name', number: friend),
        ];
        await docs.show(theme: ThemeData(brightness: brightness));
        await docs.tap(find.byTooltip('More'));
        await docs.tap(find.text('Share'));
        await docs.tap(find.text('Add people'));
        await docs.tap(find.byType(ListTile).first);
        await tester.ensureVisible(find.text('Can edit'));
        await tester.pumpAndSettle();
        await docs.tap(find.text('Can edit'));
        expect(tester.takeException(), isNull);
      },
    );
  }
}
