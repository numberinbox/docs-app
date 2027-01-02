import 'package:flutter/material.dart';
import 'package:numberinbox_docs/src/docs_store.dart';

String messageFor(DocsProblem problem) => switch (problem) {
  DocsProblem.offline => 'No internet connection.',
  DocsProblem.signedOut => 'Please sign in again to see your documents.',
  DocsProblem.readOnly => 'You are not allowed to do this here.',
  DocsProblem.notFound => 'This is no longer there, or no longer shared.',
  DocsProblem.nameTaken => 'There is already a file with this name.',
  DocsProblem.badName => "This name can't be used.",
  DocsProblem.tooLarge => 'This file is too large.',
  DocsProblem.unsupported => "This kind of file can't be opened here.",
  DocsProblem.unavailable => 'Something went wrong. Please try again.',
  DocsProblem.storageFull => 'Your storage is full.',
  DocsProblem.stopped => 'Stopped.',
  DocsProblem.notOnNumberInbox => 'This number is not on NumberInbox yet.',
  DocsProblem.yourself => "That's your own number.",
  DocsProblem.tooManyPeople => 'No more people can be added to this folder.',
  DocsProblem.tooManyTries => 'Too many tries. Please wait a minute.',
};

/// A message in the middle of the page, with a way to try again.
class Problem extends StatelessWidget {
  const Problem(this.message, {super.key, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          if (onRetry case final onRetry?) ...[
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ],
      ),
    ),
  );
}

/// Says [problem] over the bottom of the page.
void say(BuildContext context, DocsProblem problem) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(messageFor(problem))));
