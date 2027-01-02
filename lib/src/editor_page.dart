import 'dart:async';

import 'package:flutter/material.dart';
import 'package:numberinbox_docs/src/docs_store.dart';
import 'package:numberinbox_docs/src/editor_view.dart';
import 'package:numberinbox_docs/src/messages.dart';

/// Opens [file] and shows it in the editor.
class EditorPage extends StatefulWidget {
  const EditorPage({
    super.key,
    required this.store,
    required this.file,
    required this.editor,
    required this.now,
    this.opened,
    this.onShare,
  });

  /// Shares the folder the file is in; null when that is not for this person.
  /// A button here, because the editor has none of its own on a phone.
  final VoidCallback? onShare;

  final DocsStore store;
  final DocFile file;

  /// A new document comes opened.
  final OpenedDocument? opened;
  final EditorView editor;
  final DateTime Function() now;

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> with WidgetsBindingObserver {
  /// How long before its permission ends a document is opened again.
  static const _early = Duration(minutes: 5);

  OpenedDocument? _opened;
  String? _problem;
  bool _ready = false;
  bool _canRetry = true;
  Timer? _renewal;

  /// Empty when the phone's clock makes no sense of it.
  DateTime? _renewAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.opened case final opened?) {
      _show(opened);
    } else {
      _open();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _renewal?.cancel();
    super.dispose();
  }

  /// Timers stand still while the phone sleeps.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (_renewAt case final at? when !widget.now().isBefore(at)) _open();
  }

  void _show(OpenedDocument opened) {
    _opened = opened;
    _ready = false;
    _problem = null;
    _renewal?.cancel();
    final at = opened.expires.subtract(_early);
    final left = at.difference(widget.now());
    _renewAt = left > Duration.zero ? at : null;
    _renewal = left > Duration.zero ? Timer(left, _open) : null;
  }

  Future<void> _open() async {
    _renewal?.cancel();
    _renewAt = null;
    setState(() {
      _opened = null;
      _problem = null;
    });
    try {
      final opened = await widget.store.open(widget.file);
      if (_isShown) setState(() => _show(opened));
    } on DocsFailure catch (failure) {
      if (mounted) _fail(messageFor(failure.problem));
    }
  }

  void _fail(String problem, {bool canRetry = true}) => setState(() {
    _renewal?.cancel();
    _renewAt = null;
    _opened = null;
    _problem = problem;
    _canRetry = canRetry;
  });

  /// False as soon as the person leaves, while the page still slides away.
  bool get _isShown => mounted && ModalRoute.of(context)!.isCurrent;

  void _close() {
    if (_isShown) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      actions: [
        if (widget.onShare case final onShare?)
          IconButton(
            tooltip: 'Share',
            icon: const Icon(Icons.person_add_alt),
            onPressed: onShare,
          ),
      ],
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.file.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          if (_opened?.readOnly ?? false)
            Text('View only', style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
      // Always there, so that the editor does not move when it is ready.
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(4),
        child: _opened != null && !_ready
            ? const LinearProgressIndicator(minHeight: 4)
            : const SizedBox(height: 4),
      ),
    ),
    body: switch ((_opened, _problem)) {
      (final opened?, _) => KeyedSubtree(
        key: ObjectKey(opened),
        child: widget.editor(opened, (
          onReady: () {
            if (mounted) setState(() => _ready = true);
          },
          onClose: _close,
          onOutdated: () {
            if (!mounted) return;
            _fail(
              'This phone\'s web view is too old for the editor. Please update '
              'your phone\'s software, or "Android System WebView" in the '
              'Play Store.',
              canRetry: false,
            );
          },
          onFailed: () {
            if (mounted) _fail(messageFor(DocsProblem.unavailable));
          },
        )),
      ),
      (_, final problem?) => Problem(
        problem,
        onRetry: _canRetry ? _open : null,
      ),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );
}
