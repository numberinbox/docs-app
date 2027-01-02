import 'package:flutter/material.dart';
import 'package:numberinbox_docs/src/docs_store.dart';
import 'package:numberinbox_docs/src/messages.dart';

/// Asks for a name and does [make] with it; its failures stay in the dialog.
Future<T?> askName<T extends Object>(
  BuildContext context, {
  required String title,
  required String action,
  required Future<T> Function(String name) make,
  String initial = '',
}) => showDialog<T>(
  context: context,
  builder: (_) => _NameDialog<T>(
    title: title,
    action: action,
    initial: initial,
    make: make,
  ),
);

class _NameDialog<T extends Object> extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.action,
    required this.initial,
    required this.make,
  });

  final String title;
  final String action;
  final String initial;
  final Future<T> Function(String name) make;

  @override
  State<_NameDialog<T>> createState() => _NameDialogState<T>();
}

class _NameDialogState<T extends Object> extends State<_NameDialog<T>> {
  late final _name = TextEditingController(text: widget.initial)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.length,
    );
  String? _problem;
  bool _making = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _done() async {
    final name = _name.text.trim();
    if (name.isEmpty || _making) return;
    // What the mail server does not take.
    if (name.contains(RegExp(r'[/<>:"\\|?*]'))) {
      setState(() => _problem = 'A name can\'t have / < > : " \\ | ? or *');
      return;
    }
    setState(() {
      _making = true;
      _problem = null;
    });
    try {
      final made = await widget.make(name);
      if (mounted) Navigator.pop(context, made);
    } on DocsFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _making = false;
        _problem = messageFor(failure.problem);
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.title),
    content: TextField(
      controller: _name,
      autofocus: true,
      enabled: !_making,
      maxLength: 200,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(
        errorText: _problem,
        errorMaxLines: 4,
        counterText: '',
      ),
      onChanged: (_) {
        if (_problem != null) setState(() => _problem = null);
      },
      onSubmitted: (_) => _done(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _making ? null : _done,
        child: Text(widget.action),
      ),
    ],
  );
}
