import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:numberinbox_docs/numberinbox_docs.dart';

import 'fake_store.dart';

void main() {
  group('the list', () {
    testWidgets('shows folders and files', (tester) async {
      final docs = DocsTester(tester);
      docs.store.files[''] = [file('Trips', folder: true), file('Letter.docx')];
      await docs.show();
      expect(find.text('Docs'), findsOneWidget);
      expect(find.text('Trips'), findsOneWidget);
      expect(find.text('Letter.docx'), findsOneWidget);
    });

    testWidgets('says when it is loading, and when it is empty', (
      tester,
    ) async {
      final docs = DocsTester(tester);
      docs.store.wait = Completer();
      await docs.show(settle: false);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      docs.store.wait!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('No documents yet'), findsOneWidget);
    });

    testWidgets('a failure can be tried again', (tester) async {
      final docs = DocsTester(tester);
      docs.store.problem = DocsProblem.offline;
      await docs.show();
      expect(find.textContaining('No internet connection'), findsOneWidget);
      docs.store
        ..problem = null
        ..files[''] = [file('Letter.docx')];
      await docs.tap(find.text('Try again'));
      expect(find.text('Letter.docx'), findsOneWidget);
    });

    testWidgets('loads only on screen, and each time it comes back', (
      tester,
    ) async {
      final docs = DocsTester(tester);
      await docs.show(visible: false);
      expect(docs.store.asked, isEmpty);
      await docs.show();
      expect(docs.store.asked, ['list ']);
      await docs.show(visible: false);
      docs.store.files[''] = [file('Letter.docx')];
      await docs.show();
      expect(find.text('Letter.docx'), findsOneWidget);
    });

    testWidgets('a pull loads it again; a failure keeps what is shown', (
      tester,
    ) async {
      final docs = DocsTester(tester);
      docs.store.files[''] = [file('Letter.docx')];
      await docs.show();
      docs.store.problem = DocsProblem.unavailable;
      await tester.fling(find.text('Letter.docx'), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(docs.store.asked, ['list ', 'list ']);
      expect(find.text('Letter.docx'), findsOneWidget);
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('an empty list can be pulled too', (tester) async {
      final docs = DocsTester(tester);
      await docs.show();
      docs.store.files[''] = [file('Letter.docx')];
      await tester.fling(
        find.text('No documents yet'),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();
      expect(find.text('Letter.docx'), findsOneWidget);
    });

    testWidgets('a folder opens, and back leaves it', (tester) async {
      final docs = DocsTester(tester);
      docs.store.files[''] = [file('Trips', folder: true)];
      docs.store.files['Trips'] = [file('Plan.docx')];
      await docs.show();
      await docs.tap(find.text('Trips'));
      expect(find.text('Plan.docx'), findsOneWidget);
      await docs.tap(find.byType(BackButton));
      expect(find.text('Plan.docx'), findsNothing);
      expect(find.text('Trips'), findsOneWidget);
    });
  });

  testWidgets('New is named beside the pencil, on a readable blue', (
    tester,
  ) async {
    final docs = DocsTester(tester);
    await docs.show();
    final button = find.byType(FloatingActionButton);
    Finder inButton(Finder finder) =>
        find.descendant(of: button, matching: finder);

    expect(inButton(find.text('New')), findsOneWidget);
    final style = DefaultTextStyle.of(
      tester.element(inButton(find.text('New'))),
    ).style;
    expect((style.fontSize, style.fontWeight), (16, FontWeight.w500));
    // A pill, as Mail's is: round when the pencil is alone.
    expect(
      tester
          .widget<RawMaterialButton>(inButton(find.byType(RawMaterialButton)))
          .shape,
      const StadiumBorder(),
    );
    final loader =
        tester.widget<SvgPicture>(inButton(find.byType(SvgPicture))).bytesLoader
            as SvgAssetLoader;
    expect(
      (loader.packageName, loader.assetName),
      ('numberinbox_docs', 'assets/compose.svg'),
    );
    // The icon is really there to load.
    await tester.runAsync(() => loader.loadBytes(tester.element(button)));

    final ink = tester.widget<Ink>(inButton(find.byType(Ink)));
    final gradient =
        (ink.decoration! as BoxDecoration).gradient! as LinearGradient;
    expect(gradient.colors, const [
      Color(0xFF2F49B8),
      Color(0xFF3B5BDB),
      Color(0xFF4A66DE),
    ]);
    for (final color in gradient.colors) {
      expect(
        1.05 / (color.computeLuminance() + 0.05),
        greaterThanOrEqualTo(4.5),
      );
    }
  });

  testWidgets('scrolling leaves only the pencil, and each folder its own', (
    tester,
  ) async {
    final docs = DocsTester(tester);
    docs.store.files[''] = [
      file('Trips', folder: true),
      for (var i = 0; i < 30; i++) file('Letter $i.docx'),
    ];
    docs.store.files['Trips'] = [file('Plan.docx')];
    await docs.show();
    // Only the button of the page on screen.
    final name = find.descendant(
      of: find.byType(FloatingActionButton),
      matching: find.text('New'),
    );
    Future<void> scroll(double by) async {
      await tester.drag(find.byType(ListView), Offset(0, by));
      await tester.pumpAndSettle();
    }

    expect(name, findsOneWidget);
    await scroll(-300);
    expect(name, findsNothing);
    // Still named for a long press and a screen reader.
    expect(find.byTooltip('New'), findsOneWidget);
    expect(
      tester.getSize(find.byType(FloatingActionButton)),
      const Size(60, 60),
    );

    await scroll(2000);
    expect(name, findsOneWidget);

    await docs.tap(find.text('Trips'));
    expect(name, findsOneWidget);
  });

  group('opening', () {
    testWidgets('shows the editor under the file name; back reloads the list', (
      tester,
    ) async {
      final docs = DocsTester(tester);
      docs.store.files[''] = [file('Letter.docx')];
      await docs.show();
      await docs.tap(find.text('Letter.docx'));
      expect(find.text('editing Letter.docx'), findsOneWidget);
      expect(find.text('Letter.docx'), findsOneWidget);
      expect(find.text('View only'), findsNothing);
      await docs.tap(find.byType(BackButton));
      expect(find.text('editing Letter.docx'), findsNothing);
      expect(docs.store.asked, ['list ', 'open Letter.docx', 'list ']);
    });

    testWidgets('says View only when it cannot be changed', (tester) async {
      final docs = DocsTester(tester);
      docs.store
        ..files[''] = [file('Letter.docx')]
        ..readOnly = true;
      await docs.show();
      await docs.tap(find.text('Letter.docx'));
      expect(find.text('View only'), findsOneWidget);
    });

    for (final (problem, words) in const [
      (DocsProblem.offline, 'No internet connection'),
      (DocsProblem.signedOut, 'sign in again'),
      (DocsProblem.readOnly, 'not allowed'),
      (DocsProblem.notFound, 'no longer there'),
      (DocsProblem.tooLarge, 'too large'),
      (DocsProblem.unsupported, "can't be opened here"),
      (DocsProblem.unavailable, 'Something went wrong'),
    ]) {
      testWidgets('says why it failed: ${problem.name}', (tester) async {
        final docs = DocsTester(tester);
        docs.store.files[''] = [file('Letter.docx')];
        await docs.show();
        docs.store.problem = problem;
        await docs.tap(find.text('Letter.docx'));
        expect(find.textContaining(words), findsOneWidget);
        expect(docs.editors, 0);
      });
    }

    testWidgets('a failed open can be tried again', (tester) async {
      final docs = DocsTester(tester);
      docs.store.files[''] = [file('Letter.docx')];
      await docs.show();
      docs.store.problem = DocsProblem.offline;
      await docs.tap(find.text('Letter.docx'));
      docs.store.problem = null;
      await docs.tap(find.text('Try again'));
      expect(find.text('editing Letter.docx'), findsOneWidget);
    });

    testWidgets('leaving while it opens is fine', (tester) async {
      final docs = DocsTester(tester);
      docs.store.files[''] = [file('Letter.docx')];
      await docs.show();
      docs.store.wait = Completer();
      await tester.tap(find.text('Letter.docx'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byType(BackButton));
      await tester.pump(const Duration(seconds: 1));
      docs.store.wait!.complete();
      await tester.pumpAndSettle();
      expect(docs.editors, 0);
      expect(tester.takeException(), isNull);
    });
  });

  group('the editor', () {
    Future<DocsTester> editing(WidgetTester tester, {bool ready = true}) async {
      final docs = DocsTester(tester)..ready = ready;
      docs.store.files[''] = [file('Letter.docx')];
      await docs.show();
      await docs.tap(find.text('Letter.docx'));
      return docs;
    }

    testWidgets('stays as it is on another tab', (tester) async {
      final docs = await editing(tester);
      await docs.show(visible: false);
      await docs.show();
      expect(find.text('editing Letter.docx'), findsOneWidget);
      expect(docs.editors, 1);
    });

    testWidgets('shows that it loads until it is ready', (tester) async {
      final docs = await editing(tester, ready: false);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      docs.events.onReady();
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(docs.editors, 1);
    });

    testWidgets('can close the document itself', (tester) async {
      final docs = await editing(tester);
      docs.events.onClose();
      // A second word for the same must not close the list as well.
      docs.events.onClose();
      await tester.pumpAndSettle();
      expect(find.text('editing Letter.docx'), findsNothing);
      expect(find.text('Docs'), findsOneWidget);
    });

    testWidgets('asks for an update on an old phone', (tester) async {
      final docs = await editing(tester);
      docs.events.onOutdated();
      await tester.pumpAndSettle();
      expect(find.textContaining('update'), findsOneWidget);
      expect(find.text('editing Letter.docx'), findsNothing);
    });

    testWidgets('can be loaded again when it fails', (tester) async {
      final docs = await editing(tester);
      docs.events.onFailed();
      await tester.pumpAndSettle();
      expect(find.textContaining('Something went wrong'), findsOneWidget);
      await docs.tap(find.text('Try again'));
      expect(docs.editors, 2);
      expect(docs.store.asked.where((a) => a.startsWith('open')), hasLength(2));
    });

    testWidgets('opens again just before its permission ends', (tester) async {
      final docs = await editing(tester);
      await tester.pump(const Duration(hours: 5, minutes: 50));
      expect(docs.editors, 1);
      await tester.pump(const Duration(minutes: 6));
      await tester.pumpAndSettle();
      expect(docs.editors, 2);
    });

    testWidgets('opens again after a long sleep', (tester) async {
      final docs = await editing(tester);
      docs.store.expires = DateTime(2027, 1, 2, 18);
      docs.now = DateTime(2027, 1, 2, 12);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(docs.editors, 2);
    });

    testWidgets('a phone with a wrong clock does not open it on and on', (
      tester,
    ) async {
      final docs = DocsTester(tester)..now = DateTime(2030);
      docs.store.files[''] = [file('Letter.docx')];
      await docs.show();
      await docs.tap(find.text('Letter.docx'));
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(hours: 1));
      await tester.pumpAndSettle();
      expect(docs.editors, 1);
    });
  });

  group('a new document', () {
    Future<DocsTester> naming(WidgetTester tester, String kind) async {
      final docs = DocsTester(tester);
      await docs.show();
      await docs.tap(find.byTooltip('New'));
      await docs.tap(find.text(kind));
      return docs;
    }

    for (final (kind, type) in const [
      ('Document', 'docx'),
      ('Sheet', 'xlsx'),
      ('Slides', 'pptx'),
    ]) {
      testWidgets('$kind is made and opened', (tester) async {
        final docs = await naming(tester, kind);
        await tester.enterText(find.byType(TextField), '  Budget ');
        await docs.tap(find.text('Create'));
        expect(docs.store.asked.last, 'create $type Budget in ');
        expect(find.text('editing Budget.$type'), findsOneWidget);
        await docs.tap(find.byType(BackButton));
        expect(find.text('Budget.$type'), findsOneWidget);
      });
    }

    testWidgets('goes into the open folder', (tester) async {
      final docs = DocsTester(tester);
      docs.store.files[''] = [file('Trips', folder: true)];
      await docs.show();
      await docs.tap(find.text('Trips'));
      await docs.tap(find.byTooltip('New'));
      await docs.tap(find.text('Document'));
      await tester.enterText(find.byType(TextField), 'Plan');
      await docs.tap(find.text('Create'));
      expect(docs.store.asked.last, 'create docx Plan in Trips');
    });

    testWidgets('a taken name says so and keeps what was typed', (
      tester,
    ) async {
      final docs = await naming(tester, 'Document');
      await tester.enterText(find.byType(TextField), 'Budget');
      docs.store.problem = DocsProblem.nameTaken;
      await docs.tap(find.text('Create'));
      expect(find.textContaining('already'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Budget'), findsOneWidget);
      docs.store.problem = null;
      await tester.enterText(find.byType(TextField), 'Budget 2');
      await tester.pump();
      expect(find.textContaining('already'), findsNothing);
      await docs.tap(find.text('Create'));
      expect(find.text('editing Budget 2.docx'), findsOneWidget);
    });

    testWidgets('a name the server cannot keep is not sent', (tester) async {
      final docs = await naming(tester, 'Document');
      await tester.enterText(find.byType(TextField), 'a/b');
      await docs.tap(find.text('Create'));
      expect(find.textContaining("can't have"), findsOneWidget);
      await tester.enterText(find.byType(TextField), '   ');
      await docs.tap(find.text('Create'));
      expect(docs.store.asked, ['list ']);
    });

    testWidgets('two quick taps make one document', (tester) async {
      final docs = await naming(tester, 'Document');
      await tester.enterText(find.byType(TextField), 'Budget');
      docs.store.wait = Completer();
      await tester.tap(find.text('Create'));
      await tester.pump();
      await tester.tap(find.text('Create'), warnIfMissed: false);
      docs.store.wait!.complete();
      await tester.pumpAndSettle();
      expect(
        docs.store.asked.where((a) => a.startsWith('create')),
        hasLength(1),
      );
    });

    testWidgets('can be cancelled', (tester) async {
      final docs = await naming(tester, 'Document');
      await docs.tap(find.text('Cancel'));
      expect(find.text('No documents yet'), findsOneWidget);
      expect(docs.store.asked, ['list ']);
    });
  });

  group('fits', () {
    for (final brightness in Brightness.values) {
      {
        testWidgets('a small phone with the largest text, ${brightness.name}', (
          tester,
        ) async {
          tester.view
            ..physicalSize = const Size(320, 568)
            ..devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = 3.1;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearAllTestValues);
          final docs = DocsTester(tester);
          docs.store.files[''] = [
            file('A folder with a very long name indeed', folder: true),
            file('A document with a very long name indeed.docx'),
          ];
          final theme = ThemeData(brightness: brightness);
          await docs.show(theme: theme);
          final button = tester.getRect(find.byType(FloatingActionButton));
          expect(button.left, greaterThanOrEqualTo(16));
          expect(button.right, 320 - 16);
          await docs.tap(find.byTooltip('New'));
          await docs.tap(find.text('Sheet'));
          await docs.tap(find.text('Cancel'));
          docs.store.readOnly = true;
          final long = find.textContaining('.docx');
          await tester.scrollUntilVisible(
            long,
            100,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          await docs.tap(long);
          expect(find.text('View only'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
