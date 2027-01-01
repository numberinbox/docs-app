import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:numberinbox_docs/numberinbox_docs.dart';

const session = {
  'primaryAccounts': {'urn:ietf:params:jmap:filenode': 'b'},
  // Another host and port: only the path may be used.
  'apiUrl': 'http://elsewhere.test:8080/jmap/',
};

const opened = {
  'accountId': 'b',
  'fileId': 'f',
  'editorUrl': 'https://office.test/browser/1/cool.html?WOPISrc=x',
  'accessToken': 'secret-token',
  'accessTokenTtl': 1798741038416,
  'readOnly': false,
};

Map<String, Object?> node(String id, String name, {bool folder = false}) => {
  'id': id,
  '@type': folder ? 'Directory' : 'File',
  'name': name,
  'modified': '2027-01-01T12:15:03Z',
};

/// Both servers; [nodes] is what the asked folder holds.
class FakeServer implements HttpClientAdapter {
  FakeServer({this.nodes = const []});

  List<Map<String, Object?>> nodes;

  /// What the documents service answers.
  int status = 200;
  Object answer = opened;

  /// Statuses by path, for failures.
  final failing = <String, int>{};
  bool offline = false;
  Map<String, Object?>? jmapError;

  final requests = <RequestOptions>[];
  final calls = <(String, Map<String, Object?>)>[];

  late final store = HttpDocsStore(
    Dio()..httpClientAdapter = this,
    mail: Uri.parse('https://jmap.test'),
    documents: Uri.parse('https://office.test'),
    login: 'Basic me',
  );

  Map<String, Object?> get body =>
      (requests.last.data as Map).cast<String, Object?>();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (offline) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'no network',
      );
    }
    if (failing[options.uri.path] case final status?) return _json(status, {});
    return switch (options.uri.path) {
      '/jmap/session' => _json(200, session),
      '/jmap/' => _json(200, {'methodResponses': _jmap(options.data as Map)}),
      _ => _json(status, answer),
    };
  }

  List<Object> _jmap(Map request) => [
    for (final [method as String, args as Map, id] in request['methodCalls'])
      () {
        calls.add((method, args.cast()));
        if (jmapError case final error?) return ['error', error, id];
        return [
          method,
          if (method == 'FileNode/query')
            {
              'ids': [for (final node in nodes) node['id']],
            }
          else
            {
              'list': [
                for (final node in nodes)
                  if ((args['ids'] as List).contains(node['id'])) node,
              ],
            },
          id,
        ];
      }(),
  ];

  ResponseBody _json(int status, Object body) => ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      'content-type': ['application/json'],
    },
  );

  @override
  void close({bool force = false}) {}
}

Matcher fails(DocsProblem problem) =>
    throwsA(isA<DocsFailure>().having((f) => f.problem, 'problem', problem));
