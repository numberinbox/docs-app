import 'package:flutter/material.dart';
import 'package:numberinbox_docs/src/docs_store.dart';
import 'package:numberinbox_docs/src/messages.dart';

/// Where to move to; [folder] null is the top.
typedef Destination = ({DocFile? folder});

/// Picks a folder for [file], from [root] down.
class MovePage extends StatefulWidget {
  const MovePage({
    super.key,
    required this.store,
    required this.file,
    required this.from,
    this.root,
  });

  final DocsStore store;
  final DocFile file;

  /// Where the file is now.
  final DocFile? from;

  /// The highest folder that can be picked: a shared one, or the top.
  final DocFile? root;

  @override
  State<MovePage> createState() => _MovePageState();
}

class _MovePageState extends State<MovePage> {
  late final _path = <DocFile?>[widget.root];
  List<DocFile>? _folders;
  DocsProblem? _problem;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final here = _path.last;
    setState(() {
      _folders = null;
      _problem = null;
    });
    try {
      final files = await widget.store.list(here);
      if (!mounted || _path.last != here) return;
      setState(
        () => _folders = [
          for (final file in files)
            if (file.isFolder && file.id != widget.file.id) file,
        ],
      );
    } on DocsFailure catch (failure) {
      if (mounted) setState(() => _problem = failure.problem);
    }
  }

  void _up() {
    _path.removeLast();
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final here = _path.last;
    final allowed = here?.id != widget.from?.id && (here?.rights.add ?? true);
    return PopScope(
      canPop: _path.length == 1,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _up();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(here?.name ?? 'Docs')),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: FilledButton(
              onPressed: allowed
                  ? () => Navigator.pop<Destination>(context, (folder: here))
                  : null,
              child: const Text('Move here'),
            ),
          ),
        ),
        body: switch ((_folders, _problem)) {
          (_, final problem?) => Problem(messageFor(problem), onRetry: _load),
          (null, _) => const Center(child: CircularProgressIndicator()),
          (final folders?, _) when folders.isEmpty => const Problem(
            'No folders here',
          ),
          (final folders?, _) => ListView(
            children: [
              for (final folder in folders)
                ListTile(
                  leading: const Icon(Icons.folder_outlined),
                  title: Text(folder.name),
                  onTap: () {
                    _path.add(folder);
                    _load();
                  },
                ),
            ],
          ),
        },
      ),
    );
  }
}
