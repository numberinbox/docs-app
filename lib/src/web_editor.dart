import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:numberinbox_docs/src/docs_store.dart';
import 'package:numberinbox_docs/src/editor_view.dart';
import 'package:url_launcher/url_launcher.dart';

/// The editor's page, opened with the document's permission in a form.
URLRequest editorRequest(OpenedDocument document) => URLRequest(
  url: WebUri.uri(document.editorUrl),
  method: 'POST',
  headers: {'Content-Type': 'application/x-www-form-urlencoded'},
  body: Uint8List.fromList(
    utf8.encode(
      Uri(
        queryParameters: {
          'access_token': document.accessToken,
          'access_token_ttl': '${document.expires.millisecondsSinceEpoch}',
        },
      ).query,
    ),
  ),
);

enum LinkTarget { editor, outside, nowhere }

/// Where [url] may open. Documents come from other people, and so do the links in them.
LinkTarget targetOf(Uri url, {required Uri editor, required bool mainFrame}) {
  final isWeb = url.isScheme('https') || url.isScheme('http');
  if (isWeb && url.userInfo.isEmpty && url.origin == editor.origin) {
    return LinkTarget.editor;
  }
  if (!mainFrame) {
    return url.isScheme('about') || url.isScheme('blob')
        ? LinkTarget.editor
        : LinkTarget.nowhere;
  }
  return isWeb || url.isScheme('mailto') || url.isScheme('tel')
      ? LinkTarget.outside
      : LinkTarget.nowhere;
}

/// Runs before the editor's own scripts.
///
/// The free edition of Collabora turns its welcome card and its rating requests
/// on whatever the server's settings say, and loads both from its own website.
const _beforeEditor = '''
(() => {
  const fixed = {
    enableWelcomeMessage: false,
    autoShowWelcome: false,
    autoShowFeedback: false,
    feedbackUrl: '',
  };
  for (const name in fixed) {
    Object.defineProperty(window, name, {get: () => fixed[name], set() {}});
  }
  const tell = (what) => window.flutter_inappwebview.callHandler('docs', what);
  window.addEventListener('error', (event) => {
    if (event.error instanceof SyntaxError) tell('outdated');
  });
  // The editor speaks only to a page that holds it in a frame.
  window.parent = {
    postMessage(data) {
      try {
        const {MessageId, Values} = JSON.parse(data);
        if (MessageId === 'UI_Close') tell('close');
        if (MessageId === 'UI_Share') tell('share');
        // The editor shows its Share button's message only to a page that
        // says it listens.
        if (MessageId === 'App_LoadingStatus' &&
            Values?.Status === 'Document_Loaded') {
          window.postMessage(
              JSON.stringify({MessageId: 'Host_PostmessageReady'}), '*');
        }
        if (MessageId === 'App_LoadingStatus' &&
            ['Document_Loaded', 'Failed'].includes(Values?.Status)) {
          tell('ready');
        }
      } catch (_) {}
    },
  };
})();
''';

final _usedEditors = <String>{};

/// Collabora's page in a web view.
Widget webEditor(OpenedDocument document, EditorEvents events) {
  final editor = document.editorUrl;
  _usedEditors.add(editor.origin);
  return InAppWebView(
    initialUrlRequest: editorRequest(document),
    initialUserScripts: UnmodifiableListView([
      UserScript(
        source: _beforeEditor,
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
      ),
    ]),
    initialSettings: InAppWebViewSettings(
      useShouldOverrideUrlLoading: true,
      supportMultipleWindows: true,
      allowFileAccess: false,
      // No contentBlockers: on Android each file would wait for one more
      // request, for up to 15 seconds.
    ),
    onWebViewCreated: (controller) => controller.addJavaScriptHandler(
      handlerName: 'docs',
      callback: (arguments) => switch (arguments.firstOrNull) {
        'ready' => events.onReady(),
        'close' => events.onClose(),
        'outdated' => events.onOutdated(),
        'share' => events.onShare?.call(),
        _ => null,
      },
    ),
    shouldOverrideUrlLoading: (_, action) async =>
        _follow(action.request.url, editor, mainFrame: action.isForMainFrame)
        ? NavigationActionPolicy.ALLOW
        : NavigationActionPolicy.CANCEL,
    onCreateWindow: (_, action) async {
      _follow(action.request.url, editor, mainFrame: true);
      return false;
    },
    onReceivedError: (_, request, error) {
      if ((request.isForMainFrame ?? false) &&
          error.type != WebResourceErrorType.CANCELLED) {
        events.onFailed();
      }
    },
    onReceivedHttpError: (_, request, _) {
      if (request.isForMainFrame ?? false) events.onFailed();
    },
    // Without these the whole app ends, or a blank page stays.
    onRenderProcessGone: (_, _) => events.onFailed(),
    onWebContentProcessDidTerminate: (_) => events.onFailed(),
  );
}

/// Whether the web view itself goes to [url].
bool _follow(Uri? url, Uri editor, {required bool mainFrame}) {
  if (url == null) return false;
  final target = targetOf(url, editor: editor, mainFrame: mainFrame);
  if (target == LinkTarget.outside) {
    unawaited(
      launchUrl(
        url,
        mode: LaunchMode.externalApplication,
      ).catchError((_) => false),
    );
  }
  return target == LinkTarget.editor;
}

/// Removes what the editor kept on the phone, for the next person.
Future<void> forgetEditors() async {
  if (_usedEditors.isEmpty) return;
  final used = {..._usedEditors};
  _usedEditors.clear();
  final storage = WebStorageManager.instance();
  for (final origin in used) {
    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final all = WebsiteDataType.ALL;
        final records = await storage.fetchDataRecords(dataTypes: all);
        final host = Uri.parse(origin).host;
        await storage.removeDataFor(
          dataTypes: all,
          dataRecords: [
            for (final record in records)
              if (record.displayName case final name?
                  when host == name || host.endsWith('.$name'))
                record,
          ],
        );
      } else {
        await storage.deleteOrigin(origin: origin);
      }
    } catch (error) {
      debugPrint('Editor data not removed: ${error.runtimeType}');
    }
  }
}
