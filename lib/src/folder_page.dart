import 'dart:async';

import 'package:flutter/material.dart';
import 'package:numberinbox_docs/src/choices.dart';
import 'package:numberinbox_docs/src/create_button.dart';
import 'package:numberinbox_docs/src/docs_app.dart';
import 'package:numberinbox_docs/src/docs_store.dart';
import 'package:numberinbox_docs/src/editor_page.dart';
import 'package:numberinbox_docs/src/messages.dart';
import 'package:numberinbox_docs/src/move_page.dart';
import 'package:numberinbox_docs/src/new_document.dart';
import 'package:numberinbox_docs/src/share_page.dart';
import 'package:numberinbox_docs/src/shared_page.dart';
import 'package:numberinbox_docs/src/transfer.dart';

/// What is in [folder], or at the top.
class FolderPage extends StatefulWidget {
  const FolderPage({
    super.key,
    required this.app,
    required this.visible,
    this.folder,
    this.root,
  });

  final DocsApp app;
  final ValueNotifier<bool> visible;
  final DocFile? folder;

  /// The shared folder this is inside, when it is someone else's.
  final DocFile? root;

  @override
  State<FolderPage> createState() => FolderPageState();
}

class FolderPageState extends State<FolderPage> {
  List<DocFile>? _files;
  DocsProblem? _problem;

  /// Whether the create button is down to its pencil, as Mail's is.
  bool _scrolled = false;

  /// Down past the top gives the list more room; back at the top, the button
  /// says what it does again.
  bool _onScroll(ScrollUpdateNotification scroll) {
    final metrics = scroll.metrics;
    final moved = scroll.scrollDelta ?? 0;
    if (metrics.axis != Axis.vertical || moved == 0) return false;
    final down = moved > 0;
    final atTop = metrics.extentBefore <= 10;
    if ((down ? !atTop : atTop) && down != _scrolled) {
      setState(() => _scrolled = down);
    }
    return false;
  }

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
      setState(() {
        _problem = failure.problem;
        // A folder that is gone, or no longer shared: nothing in it is ours.
        if (failure.problem == DocsProblem.notFound && widget.folder != null) {
          _files = null;
        }
      });
      if (_files == null || !ModalRoute.of(context)!.isCurrent) return;
      say(context, failure.problem);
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

  static const _notForTheEditor = {
    'pdf',
    'jpg',
    'jpeg',
    'png',
    'gif',
    'heic',
    'webp',
    'mp3',
    'm4a',
    'mp4',
    'mov',
    'zip',
  };

  DocsApp get _app => widget.app;

  static String _ending(String name) =>
      name.contains('.') ? name.split('.').last.toLowerCase() : '';

  Future<void> _open(DocFile file) async {
    if (file.isFolder) {
      await _show(_inside(file, widget.root));
    } else if (_notForTheEditor.contains(_ending(file.name))) {
      await sendCopy(context, _app.store, _app.host, file);
    } else {
      await _show(_editor(file));
    }
  }

  Widget _inside(DocFile folder, DocFile? root) => FolderPage(
    app: _app,
    visible: widget.visible,
    folder: folder,
    root: root,
  );

  Widget _editor(DocFile file, [OpenedDocument? opened]) => EditorPage(
    store: _app.store,
    file: file,
    opened: opened,
    editor: _app.editor,
    now: _app.now,
    onShare: switch (widget.folder) {
      final folder? when folder.rights.share => () => _show(_sharing(folder)),
      _ => null,
    },
  );

  Widget _sharing(DocFile folder) =>
      SharePage(store: _app.store, host: _app.host, folder: folder);

  Widget _sharedWithMe() => Builder(
    builder: (context) => SharedPage(
      store: _app.store,
      host: _app.host,
      onOpen: (folder) =>
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => _inside(folder, folder))),
    ),
  );

  Future<void> _new() async {
    final kind = await choose<Object>(context, const [
      (DocType.docx, Icons.description_outlined, 'Document'),
      (DocType.xlsx, Icons.table_chart_outlined, 'Sheet'),
      (DocType.pptx, Icons.slideshow_outlined, 'Slides'),
      ('folder', Icons.folder_outlined, 'Folder'),
      ('upload', Icons.upload_file_outlined, 'Upload'),
    ]);
    if (!mounted) return;
    switch (kind) {
      case DocType type:
        final made = await askName<OpenedDocument>(
          context,
          title: 'Name',
          action: 'Create',
          make: (name) => _app.store.create(type, name, widget.folder),
        );
        if (made != null && mounted) await _show(_editor(made.file, made));
      case 'folder':
        await _newFolder();
        if (mounted) await _load();
      case 'upload':
        final files = await _app.host.pickFiles();
        if (files.isEmpty || !mounted) return;
        await upload(context, _app.store, files, widget.folder);
        if (mounted) await _load();
    }
  }

  Future<DocFile?> _newFolder() => askName<DocFile>(
    context,
    title: 'New folder',
    action: 'Create',
    make: (name) => _app.store.createFolder(name, widget.folder),
  );

  Future<void> _more(DocFile file) async {
    final rights = file.rights;
    final action = await choose<String>(context, [
      if (rights.share) ('share', Icons.person_add_alt, 'Share'),
      if (!file.isFolder) ('send', Icons.ios_share, 'Send a copy'),
      if (rights.rename) ('rename', Icons.edit_outlined, 'Rename'),
      if (rights.rename) ('move', Icons.drive_file_move_outline, 'Move'),
      if (rights.delete) ('delete', Icons.delete_outline, 'Delete'),
    ]);
    if (!mounted) return;
    switch (action) {
      case 'share':
        file.isFolder ? await _show(_sharing(file)) : await _shareFile(file);
        return;
      case 'send':
        return sendCopy(context, _app.store, _app.host, file);
      case 'rename':
        await _rename(file);
      case 'move':
        await _move(file);
      case 'delete':
        await _delete(file);
      default:
        return;
    }
    if (mounted) await _load();
  }

  Future<void> _rename(DocFile file) async {
    final ending = file.isFolder ? '' : _ending(file.name);
    final kept = ending.isEmpty
        ? ''
        : file.name.substring(file.name.length - ending.length - 1);
    await askName<bool>(
      context,
      title: 'Rename',
      action: 'Rename',
      initial: file.name.substring(0, file.name.length - kept.length),
      make: (name) async {
        await _app.store.rename(file, '$name$kept');
        return true;
      },
    );
  }

  Future<void> _move(DocFile file) async {
    final to = await Navigator.of(context).push<Destination>(
      MaterialPageRoute(
        builder: (_) => MovePage(
          store: _app.store,
          file: file,
          from: widget.folder,
          root: widget.root,
        ),
      ),
    );
    if (to != null && mounted) {
      await _try(() => _app.store.move(file, to.folder));
    }
  }

  Future<void> _delete(DocFile file) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text('Delete "${file.name}"?'),
        content: Text(
          file.isFolder
              ? 'Everything in it is deleted too. This can\'t be undone.'
              : 'This can\'t be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (sure ?? false) await _try(() => _app.store.delete(file));
  }

  /// Only folders can be shared.
  Future<void> _shareFile(DocFile file) async {
    final here = widget.folder;
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Share'),
        content: Text(
          here == null
              ? 'Only folders can be shared. Put this file in a folder first.'
              : 'Only folders can be shared, with everything in them.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              here == null ? 'Move into a new folder' : 'Share "${here.name}"',
            ),
          ),
        ],
      ),
    );
    if (!(go ?? false) || !mounted) return;
    var folder = here;
    if (folder == null) {
      folder = await _newFolder();
      if (folder == null || !mounted) return;
      final into = folder;
      if (!await _try(() => _app.store.move(file, into))) return;
    }
    if (mounted) await _show(_sharing(folder));
  }

  /// False, and said, when [change] fails.
  Future<bool> _try(Future<void> Function() change) async {
    try {
      await change();
      return true;
    } on DocsFailure catch (failure) {
      if (mounted) say(context, failure.problem);
      return false;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.folder?.name ?? 'Docs'),
      actions: [
        if (widget.folder case final folder? when folder.rights.share)
          IconButton(
            tooltip: 'Share',
            icon: const Icon(Icons.person_add_alt),
            onPressed: () => _show(_sharing(folder)),
          ),
      ],
    ),
    floatingActionButton:
        (widget.folder?.rights.add ?? true) &&
            !(_files == null && _problem != null)
        ? CreateButton(label: 'New', onPressed: _new, extended: !_scrolled)
        : null,
    body: NotificationListener<ScrollUpdateNotification>(
      onNotification: _onScroll,
      child: _body(),
    ),
  );

  Widget _body() => switch ((_files, _problem)) {
    // Nothing may turn on a hidden tab.
    (null, null) when !widget.visible.value => const SizedBox.shrink(),
    (null, null) => const Center(child: CircularProgressIndicator()),
    (null, final problem?) => Problem(messageFor(problem), onRetry: _retry),
    (final files?, _) => RefreshIndicator(
      onRefresh: _load,
      child: files.isEmpty ? _empty() : _list(files),
    ),
  };

  /// At the top only.
  Widget? _sharedEntry() => widget.folder != null
      ? null
      : ListTile(
          leading: Icon(
            Icons.folder_shared_outlined,
            color: Theme.of(context).colorScheme.primary,
          ),
          title: const Text('Shared with me'),
          onTap: () => _show(_sharedWithMe()),
        );

  /// Fills the page, so that it can be pulled.
  Widget _empty() => LayoutBuilder(
    builder: (context, size) => SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: size.maxHeight),
        child: Column(
          children: [?_sharedEntry(), const Problem('No documents yet')],
        ),
      ),
    ),
  );

  Widget _list(List<DocFile> files) {
    final first = _sharedEntry();
    final extra = first == null ? 0 : 1;
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      // Room for the button over the last file.
      padding: const EdgeInsets.only(bottom: 88),
      itemCount: files.length + extra,
      itemBuilder: (context, i) {
        if (first != null && i == 0) return first;
        final file = files[i - extra];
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
          trailing:
              file.isFolder &&
                  !file.rights.rename &&
                  !file.rights.delete &&
                  !file.rights.share
              ? null
              : IconButton(
                  tooltip: 'More',
                  icon: const Icon(Icons.more_vert),
                  onPressed: () => _more(file),
                ),
          onTap: () => _open(file),
        );
      },
    );
  }

  static IconData _iconOf(DocFile file) => file.isFolder
      ? Icons.folder_outlined
      : switch (file.name.split('.').last.toLowerCase()) {
          'docx' || 'doc' || 'odt' || 'rtf' => Icons.description_outlined,
          'xlsx' || 'xls' || 'ods' || 'csv' => Icons.table_chart_outlined,
          'pptx' || 'ppt' || 'odp' => Icons.slideshow_outlined,
          _ => Icons.insert_drive_file_outlined,
        };
}
