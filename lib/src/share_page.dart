import 'package:flutter/material.dart';
import 'package:numberinbox_docs/src/choices.dart';
import 'package:numberinbox_docs/src/docs_store.dart';
import 'package:numberinbox_docs/src/host.dart';
import 'package:numberinbox_docs/src/messages.dart';
import 'package:numberinbox_docs/src/person_picker.dart';

/// Who can see [folder], and what they may do.
class SharePage extends StatefulWidget {
  const SharePage({
    super.key,
    required this.store,
    required this.host,
    required this.folder,
  });

  final DocsStore store;
  final DocsHost host;
  final DocFile folder;

  @override
  State<SharePage> createState() => _SharePageState();
}

class _SharePageState extends State<SharePage> {
  List<Share>? _people;
  DocsProblem? _problem;
  Map<String, String> _names = const {};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
    _loadNames();
  }

  Future<void> _loadNames() async {
    final names = await widget.host.names();
    if (mounted) setState(() => _names = names);
  }

  Future<void> _load() async {
    try {
      final people = await widget.store.people(widget.folder);
      if (!mounted) return;
      setState(() {
        _people = people;
        _problem = null;
      });
    } on DocsFailure catch (failure) {
      if (mounted) setState(() => _problem = failure.problem);
    }
  }

  Future<void> _do(Future<void> Function() change) async {
    setState(() => _busy = true);
    try {
      await change();
      await _load();
    } on DocsFailure catch (failure) {
      if (mounted) say(context, failure.problem);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static const _levels = [
    (ShareLevel.view, Icons.visibility_outlined, 'Can view'),
    (ShareLevel.edit, Icons.edit_outlined, 'Can edit'),
  ];

  Future<void> _add() async {
    final number = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => PersonPicker(host: widget.host)),
    );
    if (number == null || !mounted) return;
    // The pick may have said which country a contact's number is.
    await _loadNames();
    if (!mounted) return;
    final level = await choose(context, _levels);
    if (level == null || !mounted) return;
    await _do(() => widget.store.share(widget.folder, number, level));
  }

  Future<void> _edit(Share person) async {
    final choice = await choose<Object>(context, [
      ..._levels,
      ('remove', Icons.person_remove_outlined, 'Remove access'),
    ]);
    if (choice == null || !mounted) return;
    await _do(
      () => choice is ShareLevel
          ? widget.store.setLevel(widget.folder, person.id, choice)
          : widget.store.stopSharing(widget.folder, person.id),
    );
  }

  String _nameOf(Share person) => switch (person.number) {
    null => 'Someone you shared with',
    final number => _names[number] ?? number,
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('Share "${widget.folder.name}"'),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(4),
        child: _busy
            ? const LinearProgressIndicator(minHeight: 4)
            : const SizedBox(height: 4),
      ),
    ),
    body: switch ((_people, _problem)) {
      (_, final problem?) => Problem(messageFor(problem), onRetry: _load),
      (null, _) => const Center(child: CircularProgressIndicator()),
      (final people?, _) => ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.person_add_alt),
            title: const Text('Add people'),
            enabled: !_busy,
            onTap: _add,
          ),
          const Divider(),
          if (people.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Only you can see this folder',
                textAlign: TextAlign.center,
              ),
            ),
          for (final person in people)
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: Text(_nameOf(person)),
              subtitle: Text(
                person.level == ShareLevel.edit ? 'Editor' : 'Viewer',
              ),
              enabled: !_busy,
              onTap: () => _edit(person),
            ),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Editors can add, change and rename. Only you can delete.',
            ),
          ),
        ],
      ),
    },
  );
}
