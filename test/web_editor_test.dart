import 'package:flutter_test/flutter_test.dart';
import 'package:numberinbox_docs/numberinbox_docs.dart';
import 'package:numberinbox_docs/src/web_editor.dart';

import 'fake_store.dart';

void main() {
  final editor = Uri.parse('https://office.test/browser/1/cool.html?WOPISrc=x');

  test('the token is posted, never part of the address', () {
    final request = editorRequest(
      OpenedDocument(
        file: file('Letter.docx'),
        editorUrl: editor,
        accessToken: 'a+b/c=&d',
        expires: DateTime.fromMillisecondsSinceEpoch(1798741038416),
        readOnly: false,
      ),
    );
    expect(request.method, 'POST');
    expect('${request.url}', '$editor');
    expect(Uri.splitQueryString(String.fromCharCodes(request.body!)), {
      'access_token': 'a+b/c=&d',
      'access_token_ttl': '1798741038416',
    });
    expect(
      request.headers!['Content-Type'],
      'application/x-www-form-urlencoded',
    );
  });

  group('the page', () {
    void goes(String url, LinkTarget target, {bool mainFrame = true}) => expect(
      targetOf(Uri.parse(url), editor: editor, mainFrame: mainFrame),
      target,
      reason: '$url mainFrame=$mainFrame',
    );

    test('stays on the address of the editor', () {
      goes('https://office.test/browser/1/other.html', LinkTarget.editor);
      goes('https://office.test/x', LinkTarget.editor, mainFrame: false);
    });

    test('a link in a document opens in the phone\'s browser', () {
      goes('https://example.com/a', LinkTarget.outside);
      goes('http://office.test/a', LinkTarget.outside);
      goes('https://office.test:8443/a', LinkTarget.outside);
      goes('https://office.test@evil.test/a', LinkTarget.outside);
      goes('mailto:someone@example.com', LinkTarget.outside);
      goes('tel:+12125550100', LinkTarget.outside);
    });

    test('nothing else opens', () {
      for (final url in [
        'javascript:alert(1)',
        'file:///etc/hosts',
        'intent://x#Intent;end',
        'content://contacts/people',
        'data:text/html,hello',
        'about:blank',
      ]) {
        goes(url, LinkTarget.nowhere);
      }
    });

    test('a frame inside the page shows the editor\'s own parts only', () {
      goes('about:blank', LinkTarget.editor, mainFrame: false);
      goes('blob:https://office.test/1', LinkTarget.editor, mainFrame: false);
      goes(
        'https://rating.collaboraonline.com/Welcome/welcome.html',
        LinkTarget.nowhere,
        mainFrame: false,
      );
    });
  });
}
