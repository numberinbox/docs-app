import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:numberinbox_docs/numberinbox_docs.dart';

import 'fake_store.dart';

PickedFile picked(String name) =>
    PickedFile(name: name, size: 2, open: () => Stream.value([1, 2]));

Future<DocsTester> shown(WidgetTester tester, List<DocFile> top) async {
  final docs = DocsTester(tester);
  docs.store.files[''] = top;
  await docs.show();
  return docs;
}

Future<void> choose(DocsTester docs, String file, String action) async {
  await docs.tap(
    find.descendant(
      of: find.widgetWithText(ListTile, file),
      matching: find.byTooltip('More'),
    ),
  );
  await docs.tap(find.text(action));
}

void main() {
  testWidgets('a new folder is made', (tester) async {
    final docs = await shown(tester, []);
    await docs.tap(find.byTooltip('New'));
    await docs.tap(find.text('Folder'));
    await tester.enterText(find.byType(TextField), 'Trips');
    await docs.tap(find.text('Create'));
    expect(docs.store.asked, contains('folder Trips in '));
    expect(find.text('Trips'), findsOneWidget);
  });

  testWidgets('renaming keeps the ending', (tester) async {
    final docs = await shown(tester, [file('Letter.docx')]);
    await choose(docs, 'Letter.docx', 'Rename');
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Letter',
    );
    await tester.enterText(find.byType(TextField), 'Note');
    await docs.tap(find.widgetWithText(FilledButton, 'Rename'));
    expect(docs.store.asked, contains('rename Letter.docx Note.docx'));
  });

  testWidgets('delete asks first, and says a folder takes its contents', (
    tester,
  ) async {
    final docs = await shown(tester, [file('Trips', folder: true)]);
    await choose(docs, 'Trips', 'Delete');
    expect(find.textContaining('Everything in it'), findsOneWidget);
    await docs.tap(find.text('Cancel'));
    expect(docs.store.asked, isNot(contains('delete Trips')));
    await choose(docs, 'Trips', 'Delete');
    await docs.tap(find.widgetWithText(FilledButton, 'Delete'));
    expect(docs.store.asked, contains('delete Trips'));
  });

  testWidgets('a file is moved into a folder picked', (tester) async {
    final docs = await shown(tester, [
      file('Trips', folder: true),
      file('Letter.docx'),
    ]);
    await choose(docs, 'Letter.docx', 'Move');
    expect(find.text('Letter.docx'), findsNothing);
    await docs.tap(find.text('Trips'));
    await docs.tap(find.widgetWithText(FilledButton, 'Move here'));
    expect(docs.store.asked, contains('move Letter.docx to Trips'));
  });

  testWidgets('a folder cannot be moved into itself', (tester) async {
    final docs = await shown(tester, [
      file('Trips', folder: true),
      file('Work', folder: true),
    ]);
    await choose(docs, 'Trips', 'Move');
    expect(find.widgetWithText(ListTile, 'Trips'), findsNothing);
    expect(find.widgetWithText(ListTile, 'Work'), findsOneWidget);
  });

  testWidgets('only what is allowed is offered', (tester) async {
    final docs = await shown(tester, [
      file('Read.docx', rights: const Rights()),
      file('Edit.docx', rights: const Rights(add: true, rename: true)),
    ]);
    await docs.tap(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Read.docx'),
        matching: find.byTooltip('More'),
      ),
    );
    expect(find.text('Send a copy'), findsOneWidget);
    expect(find.text('Rename'), findsNothing);
    expect(find.text('Delete'), findsNothing);
    expect(find.text('Move'), findsNothing);
    expect(find.text('Share'), findsNothing);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await docs.tap(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Edit.docx'),
        matching: find.byTooltip('More'),
      ),
    );
    expect(find.text('Rename'), findsOneWidget);
    expect(find.text('Delete'), findsNothing);
  });

  testWidgets('nothing can be added where it is not allowed', (tester) async {
    final docs = await shown(tester, [
      file('Theirs', folder: true, rights: const Rights()),
    ]);
    await docs.tap(find.text('Theirs'));
    expect(find.byTooltip('New'), findsNothing);
  });

  testWidgets('files of the phone are uploaded', (tester) async {
    final docs = await shown(tester, []);
    docs.host.picked = [picked('a.jpg'), picked('b.pdf')];
    await docs.tap(find.byTooltip('New'));
    await docs.tap(find.text('Upload'));
    expect(
      docs.store.asked,
      containsAll(['upload a.jpg in ', 'upload b.pdf in ']),
    );
  });

  testWidgets('an upload can be stopped, and a failure is said', (
    tester,
  ) async {
    final docs = await shown(tester, []);
    docs.host.picked = [picked('a.jpg'), picked('b.pdf')];
    await docs.tap(find.byTooltip('New'));
    docs.store.wait = Completer();
    await tester.tap(find.text('Upload'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('a.jpg'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    docs.store.wait!.complete();
    docs.store.wait = null;
    await tester.pumpAndSettle();
    expect(docs.store.asked, isNot(contains('upload b.pdf in ')));

    docs.store.problem = DocsProblem.storageFull;
    await docs.tap(find.byTooltip('New'));
    await docs.tap(find.text('Upload'));
    expect(find.text('Your storage is full.'), findsOneWidget);
  });

  testWidgets('a picture is handed to the phone, not the editor', (
    tester,
  ) async {
    final docs = await shown(tester, [file('photo.JPG')]);
    docs.store.content = utf8.encode('pixels');
    await docs.tap(find.text('photo.JPG'));
    expect(utf8.decode(docs.host.sent['photo.JPG']!), 'pixels');
    expect(docs.editors, 0);
  });

  testWidgets('a copy of a document can be sent', (tester) async {
    final docs = await shown(tester, [file('Letter.docx')]);
    await choose(docs, 'Letter.docx', 'Send a copy');
    expect(docs.host.sent.keys, ['Letter.docx']);
  });
}
