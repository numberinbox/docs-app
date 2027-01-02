// The smallest phone, the largest text, dark, and right to left.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:numberinbox_docs/numberinbox_docs.dart';

import 'fake_store.dart';

const long =
    'A very long name of a folder or a document that does not fit.docx';

void main() {
  for (final (direction, brightness) in [
    (TextDirection.ltr, Brightness.dark),
    (TextDirection.rtl, Brightness.light),
  ]) {
    testWidgets('every screen fits, ${direction.name} ${brightness.name}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final docs = DocsTester(tester);
      docs.store.files[''] = [file(long, folder: true), file(long)];
      docs.store.sharedPeople[long] = [
        const Share(id: 'c', level: ShareLevel.edit),
      ];
      docs.store.shared.add(
        SharedFolder(folder: file(long, folder: true), owner: '+12125550101'),
      );
      docs.host.people = [const Person(name: long, number: '+12125550101')];
      await docs.show(theme: ThemeData(brightness: brightness));
      // The app sets no direction of its own; the host's locale does.
      await tester.pumpWidget(
        Directionality(
          textDirection: direction,
          child: tester.widget(find.byType(DocsApp)),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder.first);
        await tester.tap(finder.first);
        await tester.pumpAndSettle();
      }

      Future<void> back() async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      await tap(find.byTooltip('New'));
      await back();
      await tap(find.byTooltip('More'));
      await tap(find.text('Share'));
      await tap(find.text('Add people'));
      await back();
      await back();
      await tap(find.byTooltip('More'));
      await tap(find.text('Rename'));
      await back();
      await tap(find.byTooltip('More'));
      await tap(find.text('Delete'));
      await back();
      await tap(find.byTooltip('More'));
      await tap(find.text('Move'));
      await back();
      await tap(find.text('Shared with me'));
      await back();
    });
  }
}
