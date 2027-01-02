import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:numberinbox_docs/numberinbox_docs.dart';
import 'package:numberinbox_docs/src/editor_view.dart';

DocFile file(
  String name, {
  bool folder = false,
  Rights rights = Rights.all,
  String account = 'b',
}) => DocFile(
  id: name,
  accountId: account,
  name: name,
  isFolder: folder,
  rights: rights,
);

/// The phone, as the tests see it.
class FakeHost implements DocsHost {
  var picked = <PickedFile>[];
  var people = <Person>[];
  final sent = <String, List<int>>{};

  @override
  Future<List<PickedFile>> pickFiles() async => picked;

  @override
  Future<void> send(String name, Uint8List bytes) async => sent[name] = bytes;

  /// Whose number each country question was about.
  final asked = <String?>[];

  /// The countries chosen so far, by the number as saved.
  final chosen = <String, String>{};

  @override
  Future<List<Person>> contacts() async => people;

  @override
  Future<Map<String, String>> names() async => {
    for (final person in people)
      ?international(person.number) ?? chosen[person.number]: person.name,
  };

  @override
  String? international(String typed) {
    final digits = typed.replaceAll(RegExp(r'[^0-9+]'), '');
    return digits.startsWith('+') && digits.length > 8 ? digits : null;
  }

  @override
  Future<String?> withCountry(
    BuildContext context,
    String local, {
    String? name,
  }) async {
    asked.add(name);
    return chosen[local] = '+1$local';
  }
}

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

  final shared = <SharedFolder>[];
  final sharedPeople = <String, List<Share>>{};
  Uint8List content = Uint8List(0);

  @override
  Future<DocFile> createFolder(String name, [DocFile? folder]) async {
    await _ask('folder $name in ${folder?.name ?? ''}');
    final made = file(name, folder: true);
    (files[folder?.name ?? ''] ??= []).add(made);
    return made;
  }

  @override
  Future<void> rename(DocFile file, String name) =>
      _ask('rename ${file.name} $name');

  @override
  Future<void> move(DocFile file, DocFile? folder) =>
      _ask('move ${file.name} to ${folder?.name ?? ''}');

  @override
  Future<void> delete(DocFile file) => _ask('delete ${file.name}');

  @override
  Future<void> upload(
    String name,
    Stream<List<int>> data,
    int size, {
    DocFile? folder,
    void Function(double done)? onProgress,
    UploadStop? stop,
  }) async {
    onProgress?.call(0.5);
    await _ask('upload $name in ${folder?.name ?? ''}');
    if (stop?.stopped ?? false) throw const DocsFailure(DocsProblem.stopped);
  }

  @override
  Future<Uint8List> download(DocFile file) async {
    await _ask('download ${file.name}');
    return content;
  }

  @override
  Future<List<SharedFolder>> sharedWithMe() async {
    await _ask('shared');
    return shared;
  }

  @override
  Future<List<Share>> people(DocFile folder) async {
    await _ask('people ${folder.name}');
    return sharedPeople[folder.name] ?? [];
  }

  @override
  Future<void> share(DocFile folder, String number, ShareLevel level) =>
      _ask('share ${folder.name} $number ${level.name}');

  @override
  Future<void> setLevel(DocFile folder, String person, ShareLevel level) =>
      _ask('level ${folder.name} $person ${level.name}');

  @override
  Future<void> stopSharing(DocFile folder, String person) =>
      _ask('unshare ${folder.name} $person');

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
  final host = FakeHost();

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
        host: host,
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
