import 'package:flutter/material.dart';

/// A sheet of things to choose from.
Future<T?> choose<T>(
  BuildContext context,
  List<(T value, IconData icon, String name)> choices,
) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  builder: (context) => SafeArea(
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (value, icon, name) in choices)
            ListTile(
              leading: Icon(icon),
              title: Text(name),
              onTap: () => Navigator.pop(context, value),
            ),
        ],
      ),
    ),
  ),
);
