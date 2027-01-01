import 'dart:async';

import 'package:flutter/material.dart';
import 'package:numberinbox_docs/src/docs_brand.dart';
import 'package:numberinbox_docs/src/docs_store.dart';
import 'package:numberinbox_docs/src/editor_page.dart';
import 'package:numberinbox_docs/src/editor_view.dart';
import 'package:numberinbox_docs/src/messages.dart';
import 'package:numberinbox_docs/src/new_document.dart';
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
    this.editor = webEditor,
    this.now = DateTime.now,
  });

  final DocsStore store;
  final ThemeData theme;

  /// Whether it is on screen. It loads each time it comes there.
  final bool visible;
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
    home: _FolderPage(app: widget, visible: _visible),
  );
}

/// What is in [folder], or at the top.
class _FolderPage extends StatefulWidget {
  const _FolderPage({required this.app, required this.visible, this.folder});

  final DocsApp app;
  final ValueNotifier<bool> visible;
  final DocFile? folder;

  @override
  State<_FolderPage> createState() => _FolderPageState();
}

class _FolderPageState extends State<_FolderPage> {
  List<DocFile>? _files;
  DocsProblem? _problem;

  @override
  void initState() {
    super.initState();
    widget.visible.addListener(_cameOrWent);
    if (widget.visible.value) _load();
  }

  @override
  void dispose() {
    widget.visible.removeListener(_cameOrWent);
    super.dispose();
  }

  void _cameOrWent() {
    setState(() {});
    if (widget.visible.value) _load();
  }

  Future<void> _load() async {
    try {
      final files = await widget.app.store.list(widget.folder);
      if (!mounted) return;
      setState(() {
        _files = files;
        _problem = null;
      });
    } on DocsFailure catch (failure) {
      if (!mounted) return;
      setState(() => _problem = failure.problem);
      if (_files == null || !ModalRoute.of(context)!.isCurrent) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(messageFor(failure.problem))));
    }
  }

  void _retry() {
    setState(() => _problem = null);
    _load();
  }

  Future<void> _show(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (mounted) await _load();
  }

  void _open(DocFile file) => _show(
    file.isFolder
        ? _FolderPage(app: widget.app, visible: widget.visible, folder: file)
        : _editor(file),
  );

  Widget _editor(DocFile file, [OpenedDocument? opened]) => EditorPage(
    store: widget.app.store,
    file: file,
    opened: opened,
    editor: widget.app.editor,
    now: widget.app.now,
  );

  Future<void> _new() async {
    final made = await newDocument(context, widget.app.store, widget.folder);
    if (made != null && mounted) await _show(_editor(made.file, made));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.folder?.name ?? 'Docs')),
    floatingActionButton: FloatingActionButton(
      // One for each page: the same tag would fly between them.
      heroTag: null,
      tooltip: 'New document',
      onPressed: _new,
      child: const Icon(Icons.add),
    ),
    body: switch ((_files, _problem)) {
      // Nothing may turn on a hidden tab.
      (null, null) when !widget.visible.value => null,
      (null, null) => const Center(child: CircularProgressIndicator()),
      (null, final problem?) => Problem(messageFor(problem), onRetry: _retry),
      (final files?, _) => RefreshIndicator(
        onRefresh: _load,
        child: files.isEmpty ? _empty() : _list(files),
      ),
    },
  );

  /// Fills the page, so that it can be pulled.
  Widget _empty() => LayoutBuilder(
    builder: (context, size) => SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: size.maxHeight),
        child: const Problem('No documents yet'),
      ),
    ),
  );

  Widget _list(List<DocFile> files) => ListView.builder(
    physics: const AlwaysScrollableScrollPhysics(),
    // Room for the button over the last file.
    padding: const EdgeInsets.only(bottom: 88),
    itemCount: files.length,
    itemBuilder: (context, i) {
      final file = files[i];
      final modified = file.modified?.toLocal();
      return ListTile(
        leading: Icon(
          _iconOf(file),
          color: Theme.of(context).colorScheme.primary,
        ),
        title: Text(file.name, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: file.isFolder || modified == null
            ? null
            : Text(
                MaterialLocalizations.of(context).formatMediumDate(modified),
              ),
        onTap: () => _open(file),
      );
    },
  );

  static IconData _iconOf(DocFile file) => file.isFolder
      ? Icons.folder_outlined
      : switch (file.name.split('.').last.toLowerCase()) {
          'docx' || 'doc' || 'odt' || 'rtf' => Icons.description_outlined,
          'xlsx' || 'xls' || 'ods' || 'csv' => Icons.table_chart_outlined,
          'pptx' || 'ppt' || 'odp' => Icons.slideshow_outlined,
          _ => Icons.insert_drive_file_outlined,
        };
}
