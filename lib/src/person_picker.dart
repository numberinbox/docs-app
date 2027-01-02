import 'package:flutter/material.dart';
import 'package:numberinbox_docs/src/host.dart';

/// Picks a contact or a typed number; gives the number in international form.
class PersonPicker extends StatefulWidget {
  const PersonPicker({super.key, required this.host});

  final DocsHost host;

  @override
  State<PersonPicker> createState() => _PersonPickerState();
}

class _PersonPickerState extends State<PersonPicker> {
  List<Person> _people = const [];
  Map<String, String> _names = const {};
  String _query = '';

  @override
  void initState() {
    super.initState();
    widget.host.names().then((names) {
      if (mounted) setState(() => _names = names);
    });
    widget.host.contacts().then((people) {
      if (!mounted) return;
      setState(
        () => _people = [
          ...people,
        ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
      );
    });
  }

  Future<void> _pick(String saved, {String? name}) async {
    final number =
        widget.host.international(saved) ??
        await widget.host.withCountry(context, saved, name: name);
    if (number != null && mounted) Navigator.pop(context, number);
  }

  static final _typedNumber = RegExp(r'^\+?[\d\s().-]{5,}$');

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final found = [
      for (final person in _people)
        if (person.name.toLowerCase().contains(query) ||
            person.number.contains(query))
          person,
    ];
    final typed = _typedNumber.hasMatch(query) ? _query.trim() : null;
    return Scaffold(
      appBar: AppBar(title: const Text('Add people')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              decoration: const InputDecoration(hintText: 'Name or number'),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: found.length + (typed == null ? 0 : 1),
              itemBuilder: (context, i) {
                if (typed != null && i == 0) {
                  return ListTile(
                    leading: const Icon(Icons.dialpad),
                    title: Text(switch (widget.host.international(typed)) {
                      final number? => 'Share with ${_names[number] ?? number}',
                      null => 'Share with $typed',
                    }),
                    onTap: () => _pick(typed),
                  );
                }
                final person = found[i - (typed == null ? 0 : 1)];
                return ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: Text(person.name),
                  subtitle: Text(person.number),
                  onTap: () => _pick(person.number, name: person.name),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
