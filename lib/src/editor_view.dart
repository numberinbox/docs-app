import 'package:flutter/widgets.dart';
import 'package:numberinbox_docs/src/docs_store.dart';

/// Draws the editor of [document]. Tests draw their own.
typedef EditorView = Widget Function(
  OpenedDocument document,
  EditorEvents events,
);

typedef EditorEvents = ({
  /// The document is on screen.
  VoidCallback onReady,

  /// The person closed the document inside the editor.
  VoidCallback onClose,

  /// The phone's web view cannot run the editor.
  VoidCallback onOutdated,

  /// The editor did not load.
  VoidCallback onFailed,

  /// The Share button inside the editor; null when this cannot be shared.
  VoidCallback? onShare,
});
