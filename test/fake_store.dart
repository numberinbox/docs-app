import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:numberinbox_docs/numberinbox_docs.dart';
import 'package:numberinbox_docs/src/editor_view.dart';

DocFile file(String name, {bool folder = false}) =>
    DocFile(id: name, accountId: 'b', name: name, isFolder: folder);

/// Keeps files by the name of their folder; '' is the top.
class FakeStore implements DocsStore {
  final files = <String, List<DocFile>>{};
  DocsProblem? problem;

  /// Holds answers back while set.
  Completer<void>? wait;
  bool readOnly = false;
  DateTime expires = DateTime(2027, 1, 1, 18);
  final asked = <String>[];

  Future<void> _ask(String what) async {
    asked.add(what);
    await wait?.future;
    if (problem case final problem?) throw DocsFailure(problem);
  }

  @override
  Future<List<DocFile>> list([DocFile? folder]) async {
    await _ask('list ${folder?.name ?? ''}');
    return files[folder?.name ?? ''] ?? [];
  }

  @override
  Future<OpenedDocument> open(DocFile file) async {
    await _ask('open ${file.name}');
    return _opened(file);
  }

  @override
  Future<OpenedDocument> create(
    DocType type,
    String name, [
    DocFile? folder,
  ]) async {
    await _ask('create ${type.name} $name in ${folder?.name ?? ''}');
    final made = file('$name.${type.name}');
    (files[folder?.name ?? ''] ??= []).add(made);
    return _opened(made);
  }

  OpenedDocument _opened(DocFile file) => OpenedDocument(
    file: file,
    editorUrl: Uri.parse('https://office.test/cool.html'),
    accessToken: 'secret-token',
    expires: expires,
    readOnly: readOnly,
  );
}

/// The Docs tab with a stand-in for the editor.
class DocsTester {
  DocsTester(this.tester);

  final WidgetTester tester;
  final store = FakeStore();

  /// Whether an editor is ready as soon as it starts.
  bool ready = true;

  /// How many editors were started.
  int editors = 0;
  late EditorEvents events;
  DateTime now = DateTime(2027, 1, 1, 12);

  Future<void> show({
    bool visible = true,
    ThemeData? theme,
    bool settle = true,
  }) async {
    await tester.pumpWidget(
      DocsApp(
        store: store,
        theme: theme ?? ThemeData(),
        visible: visible,
        now: () => now,
        editor: (document, events) {
          this.events = events;
          return _Editor(
            document.file.name,
            onStart: () {
              editors++;
              if (ready) scheduleMicrotask(events.onReady);
            },
          );
        },
      ),
    );
    settle ? await tester.pumpAndSettle() : await tester.pump();
  }

  Future<void> tap(Finder finder) async {
    await tester.tap(finder);
    if (ready) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }
  }
}

class _Editor extends StatefulWidget {
  const _Editor(this.name, {required this.onStart});

  final String name;
  final VoidCallback onStart;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  @override
  void initState() {
    super.initState();
    widget.onStart();
  }

  @override
  Widget build(BuildContext context) => Text('editing ${widget.name}');
}
