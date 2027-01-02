import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:numberinbox_docs/numberinbox_docs.dart';

const session = {
  'primaryAccounts': {'urn:ietf:params:jmap:filenode': 'b'},
  // Another host and port: only the path may be used.
  'apiUrl': 'http://elsewhere.test:8080/jmap/',
  'uploadUrl': 'http://elsewhere.test:8080/jmap/upload/{accountId}/',
  'downloadUrl': 'http://elsewhere.test:8080/jmap/download/{accountId}/{blobId}/{name}?accept={type}',
  'capabilities': {
    'urn:ietf:params:jmap:core': {'maxSizeUpload': 100},
  },
  'accounts': {
    'b': {'name': '+12125550100@numberinbox.com'},
  },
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

  /// Other accounts that shared something, by id, with what they show.
  final others = <String, (String, List<Map<String, Object?>>)>{};

  /// Why the mail server refuses the next change, by what it was:
  /// create, update or destroy.
  final refusals = <String, String>{};

  /// What an `ACL` request answers, and whose id it then shows.
  int aclStatus = 200;
  String found = 'c';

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
    final path = options.uri.path;
    if (requestStream != null &&
        (path.startsWith('/jmap/upload/') || path.startsWith('/dav/'))) {
      sent = await requestStream.fold<List<int>>([], (all, more) => all + more);
    }
    if (path.startsWith('/dav/')) return _json(aclStatus, {});
    if (path.startsWith('/jmap/upload/')) {
      return _json(201, {'blobId': 'blob'});
    }
    if (path.startsWith('/jmap/download/')) {
      return ResponseBody.fromString('the content', 200);
    }
    return switch (path) {
      '/jmap/session' => _json(200, {
        ...session,
        'accounts': {
          ...session['accounts'] as Map,
          for (final MapEntry(:key, :value) in others.entries)
            key: {'name': value.$1},
        },
      }),
      '/jmap/' => _json(200, {'methodResponses': _jmap(options.data as Map)}),
      _ => _json(status, answer),
    };
  }

  List<int> sent = [];

  List<Object> _jmap(Map request) => [
    for (final [method as String, args as Map, id] in request['methodCalls'])
      () {
        calls.add((method, args.cast()));
        if (jmapError case final error?) return ['error', error, id];
        final here = others[args['accountId']]?.$2 ?? nodes;
        return [
          method,
          switch (method) {
            'FileNode/query' => {
              'ids': [for (final node in here) node['id']],
            },
            'FileNode/set' => _set(args),
            _ => {
              'list': [
                for (final node in here)
                  if (args['ids'] == null ||
                      (args['ids'] as List).contains(node['id']))
                    node,
                if ((args['ids'] as List?)?.contains('new') ?? false)
                  {
                    'id': 'new',
                    'shareWith': {
                      found: {'mayRead': true},
                    },
                  },
              ],
            },
          },
          id,
        ];
      }(),
  ];

  Map<String, Object?> _set(Map args) {
    Object refused(String why) => {'type': why};
    return {
      if (args['create'] case final Map create)
        if (refusals['create'] case final why?)
          'notCreated': {for (final key in create.keys) key: refused(why)}
        else
          'created': {
            for (final key in create.keys) key: {'id': 'new'},
          },
      if (args['update'] case final Map update)
        if (refusals['update'] case final why?)
          'notUpdated': {for (final key in update.keys) key: refused(why)}
        else
          'updated': {for (final key in update.keys) key: null},
      if (args['destroy'] case final List destroy)
        if (refusals['destroy'] case final why?)
          'notDestroyed': {for (final key in destroy) key: refused(why)}
        else
          'destroyed': destroy,
    };
  }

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
