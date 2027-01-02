import 'dart:typed_data';

import 'package:flutter/widgets.dart';

/// A file chosen on the phone.
class PickedFile {
  const PickedFile({
    required this.name,
    required this.size,
    required this.open,
  });

  final String name;
  final int size;
  final Stream<List<int>> Function() open;
}

/// Someone saved on the phone. [number] is as saved there.
class Person {
  const Person({required this.name, required this.number});

  final String name;
  final String number;
}

/// What the app around Docs does for it, with the phone.
abstract interface class DocsHost {
  Future<List<PickedFile>> pickFiles();

  /// Hands a copy to the phone's share sheet.
  Future<void> send(String name, Uint8List bytes);

  /// Empty when the person does not allow it.
  Future<List<Person>> contacts();

  /// [typed] in international form, or null without a country.
  String? international(String typed);

  /// Asks which country [local] belongs to; null when given up.
  Future<String?> withCountry(BuildContext context, String local);
}

/// The names saved for numbers, by number in international form.
Future<Map<String, String>> namesByNumber(DocsHost host) async {
  final names = <String, String>{};
  for (final person in await host.contacts()) {
    if (host.international(person.number) case final number?) {
      names.putIfAbsent(number, () => person.name);
    }
  }
  return names;
}
