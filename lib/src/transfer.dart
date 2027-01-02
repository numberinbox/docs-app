import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:numberinbox_docs/src/docs_store.dart';
import 'package:numberinbox_docs/src/host.dart';
import 'package:numberinbox_docs/src/messages.dart';

/// Sends [files] into [folder], one after another, until stopped.
Future<void> upload(
  BuildContext context,
  DocsStore store,
  List<PickedFile> files,
  DocFile? folder,
) async {
  final problem = await _during<DocsProblem>(context, (
    label,
    progress,
    stop,
  ) async {
    try {
      for (final (i, file) in files.indexed) {
        label('Uploading ${file.name} (${i + 1} of ${files.length})');
        progress(0);
        await store.upload(
          file.name,
          file.open(),
          file.size,
          folder: folder,
          onProgress: progress,
          stop: stop,
        );
        if (stop.stopped) break;
      }
    } on DocsFailure catch (failure) {
      return failure.problem;
    }
    return null;
  }, canStop: true);
  if (problem != null && problem != DocsProblem.stopped && context.mounted) {
    say(context, problem);
  }
}

/// Fetches [file] and hands it to the phone.
Future<void> sendCopy(
  BuildContext context,
  DocsStore store,
  DocsHost host,
  DocFile file,
) async {
  final result = await _during<Object>(context, (label, progress, stop) async {
    label('Getting ${file.name}');
    try {
      return await store.download(file);
    } on DocsFailure catch (failure) {
      return failure.problem;
    }
  });
  if (result case final DocsProblem problem) {
    if (context.mounted) say(context, problem);
  } else if (result != null) {
    await host.send(file.name, result as Uint8List);
  }
}

typedef _Work<T> = Future<T?> Function(
  void Function(String) label,
  void Function(double?) progress,
  UploadStop stop,
);

/// Runs [work] under a dialog that says what is going on.
Future<T?> _during<T>(
  BuildContext context,
  _Work<T> work, {
  bool canStop = false,
}) => showDialog<T>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _Transfer<T>(work: work, canStop: canStop),
);

class _Transfer<T> extends StatefulWidget {
  const _Transfer({required this.work, required this.canStop});

  final _Work<T> work;
  final bool canStop;

  @override
  State<_Transfer<T>> createState() => _TransferState<T>();
}

class _TransferState<T> extends State<_Transfer<T>> {
  final _stop = UploadStop();
  String _label = '';
  double? _progress;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    await Future<void>.value();
    final result = await widget.work(
      (label) {
        if (mounted) setState(() => _label = label);
      },
      (progress) {
        if (mounted) setState(() => _progress = progress);
      },
      _stop,
    );
    if (mounted) Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: AlertDialog(
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_label),
          const SizedBox(height: 16),
          LinearProgressIndicator(value: widget.canStop ? _progress : null),
        ],
      ),
      actions: [
        if (widget.canStop)
          TextButton(onPressed: _stop.stop, child: const Text('Cancel')),
      ],
    ),
  );
}
