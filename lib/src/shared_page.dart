import 'package:flutter/material.dart';
import 'package:numberinbox_docs/src/docs_store.dart';
import 'package:numberinbox_docs/src/host.dart';
import 'package:numberinbox_docs/src/messages.dart';

/// The folders others shared, by owner.
class SharedPage extends StatefulWidget {
  const SharedPage({
    super.key,
    required this.store,
    required this.host,
    required this.onOpen,
  });

  final DocsStore store;
  final DocsHost host;
  final Future<void> Function(DocFile folder) onOpen;

  @override
  State<SharedPage> createState() => _SharedPageState();
}

class _SharedPageState extends State<SharedPage> {
  List<SharedFolder>? _shared;
  DocsProblem? _problem;
  Map<String, String> _names = const {};

  @override
  void initState() {
    super.initState();
    _load();
    namesByNumber(widget.host).then((names) {
      if (mounted) setState(() => _names = names);
    });
  }

  Future<void> _load() async {
    try {
      final shared = await widget.store.sharedWithMe();
      if (!mounted) return;
      setState(() {
        _shared = shared;
        _problem = null;
      });
    } on DocsFailure catch (failure) {
      if (mounted) setState(() => _problem = failure.problem);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Shared with me')),
    body: switch ((_shared, _problem)) {
      (_, final problem?) => Problem(messageFor(problem), onRetry: _load),
      (null, _) => const Center(child: CircularProgressIndicator()),
      (final shared?, _) => RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (shared.isEmpty) const Problem('Nothing is shared with you yet'),
            for (final (i, item) in shared.indexed) ...[
              if (i == 0 || shared[i - 1].owner != item.owner)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Text(
                    _names[item.owner] ?? item.owner,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              ListTile(
                leading: Icon(
                  Icons.folder_shared_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: Text(item.folder.name),
                subtitle: Text(
                  item.folder.rights.add ? 'Can edit' : 'Can view',
                ),
                onTap: () async {
                  await widget.onOpen(item.folder);
                  if (mounted) await _load();
                },
              ),
            ],
          ],
        ),
      ),
    },
  );
}
