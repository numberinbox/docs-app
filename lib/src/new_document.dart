import 'package:flutter/material.dart';
import 'package:numberinbox_docs/src/docs_store.dart';
import 'package:numberinbox_docs/src/messages.dart';

/// Asks for a kind and a name, and makes the document in [folder].
Future<OpenedDocument?> newDocument(
  BuildContext context,
  DocsStore store,
  DocFile? folder,
) async {
  final type = await showModalBottomSheet<DocType>(
    context: context,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (type, icon, name) in const [
              (DocType.docx, Icons.description_outlined, 'Document'),
              (DocType.xlsx, Icons.table_chart_outlined, 'Sheet'),
              (DocType.pptx, Icons.slideshow_outlined, 'Slides'),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(name),
                onTap: () => Navigator.pop(context, type),
              ),
          ],
        ),
      ),
    ),
  );
  if (type == null || !context.mounted) return null;
  return showDialog<OpenedDocument>(
    context: context,
    builder: (_) =>
        _NameDialog(make: (name) => store.create(type, name, folder)),
  );
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.make});

  final Future<OpenedDocument> Function(String name) make;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _name = TextEditingController();
  String? _problem;
  bool _making = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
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
    title: const Text('Name'),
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
      onSubmitted: (_) => _create(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _making ? null : _create,
        child: const Text('Create'),
      ),
    ],
  );
}
