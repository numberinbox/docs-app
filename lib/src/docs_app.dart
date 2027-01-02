import 'dart:async';

import 'package:flutter/material.dart';
import 'package:numberinbox_docs/src/docs_brand.dart';
import 'package:numberinbox_docs/src/docs_store.dart';
import 'package:numberinbox_docs/src/editor_view.dart';
import 'package:numberinbox_docs/src/folder_page.dart';
import 'package:numberinbox_docs/src/host.dart';
import 'package:numberinbox_docs/src/web_editor.dart';

/// The documents kept in [store], with its own pages and back button.
///
/// Give it a key of its own for each account, so nothing of the last one is kept.
class DocsApp extends StatefulWidget {
  const DocsApp({
    super.key,
    required this.store,
    required this.theme,
    required this.visible,
    required this.host,
    this.editor = webEditor,
    this.now = DateTime.now,
  });

  final DocsStore store;
  final ThemeData theme;

  /// Whether it is on screen. It loads each time it comes there.
  final bool visible;
  final DocsHost host;
  final EditorView editor;
  final DateTime Function() now;

  @override
  State<DocsApp> createState() => _DocsAppState();
}

class _DocsAppState extends State<DocsApp> {
  late final _visible = ValueNotifier(widget.visible);

  @override
  void didUpdateWidget(DocsApp old) {
    super.didUpdateWidget(old);
    _visible.value = widget.visible;
  }

  @override
  void dispose() {
    _visible.dispose();
    unawaited(forgetEditors());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'NumberInbox Docs',
    debugShowCheckedModeBanner: false,
    theme: NumberInboxDocsBrand.theme(widget.theme),
    home: FolderPage(app: widget, visible: _visible),
  );
}
