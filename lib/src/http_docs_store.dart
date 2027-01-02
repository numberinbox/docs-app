import 'dart:math';
import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:dio/dio.dart';
import 'package:numberinbox_docs/src/docs_store.dart';

const _fileNode = 'urn:ietf:params:jmap:filenode';

/// The most files the mail server describes in one answer.
const _atOnce = 500;

/// The folders a number is looked up on; never shown.
const _helper = '.share-';

/// Files from the mail server at [mail]; opening them through the documents
/// service at [documents]. [login] goes to these two and nowhere else.
class HttpDocsStore implements DocsStore {
  HttpDocsStore(
    this._dio, {
    required this.mail,
    required this.documents,
    required this.login,
    SharedNumbers? numbers,
  }) : _numbers = numbers ?? _Forgotten();

  final SharedNumbers _numbers;

  final Dio _dio;
  final Uri mail;
  final Uri documents;
  final String login;

  _Session? _session;

  @override
  Future<List<DocFile>> list([DocFile? folder]) => _guarded(() async {
    final own = (await _mailSession()).account;
    final account = folder?.accountId ?? own;
    final found = await _call(account, 'FileNode/query', {
      'filter': folder == null ? {'isTopLevel': true} : {'parentId': folder.id},
    });
    final ids = (found['ids'] as List).cast<String>();
    final files = <DocFile>[];
    final leftOver = <String>[];
    for (final some in ids.slices(_atOnce)) {
      final answer = await _call(account, 'FileNode/get', {
        'ids': some,
        'properties': [
          'id',
          '@type',
          'name',
          'modified',
          if (account != own) 'myRights',
        ],
      });
      for (final node in (answer['list'] as List).cast<Map>()) {
        final type = node['@type'];
        if (type != 'File' && type != 'Directory') continue;
        final name = node['name'] as String;
        final modified = DateTime.tryParse('${node['modified']}');
        if (folder == null && name.startsWith(_helper)) {
          // Old enough not to be one a share is using now.
          if (modified != null &&
              DateTime.now().difference(modified).inMinutes > 10) {
            leftOver.add(node['id'] as String);
          }
          continue;
        }
        files.add(
          DocFile(
            id: node['id'] as String,
            accountId: account,
            name: name,
            isFolder: type == 'Directory',
            modified: modified,
            rights: account == own
                ? Rights.all
                : type == 'Directory'
                ? _rights(node['myRights'])
                // The mail server says rights on folders only.
                : folder?.rights ?? const Rights(),
          ),
        );
      }
    }
    if (leftOver.isNotEmpty) {
      await _remove(account, leftOver).catchError((_) {});
    }
    return files..sort(_foldersThenNames);
  });

  static Rights _rights(Object? rights) => switch (rights) {
    final Map may => Rights(
      add: may['mayAddChildren'] == true,
      change: may['mayModifyContent'] == true,
      rename: may['mayRename'] == true,
      delete: may['mayDelete'] == true,
      share: may['mayShare'] == true,
    ),
    _ => const Rights(),
  };

  @override
  Future<DocFile> createFolder(String name, [DocFile? folder]) =>
      _guarded(() async {
        final own = (await _mailSession()).account;
        final account = folder?.accountId ?? own;
        return DocFile(
          id: await _makeFolder(account, name, folder?.id),
          accountId: account,
          name: name,
          isFolder: true,
          rights: account == own ? Rights.all : folder!.rights,
        );
      });

  @override
  Future<void> rename(DocFile file, String name) =>
      _guarded(() => _change(file, {'name': name}));

  @override
  Future<void> move(DocFile file, DocFile? folder) =>
      _guarded(() => _change(file, {'parentId': folder?.id}));

  @override
  Future<void> delete(DocFile file) =>
      _guarded(() => _remove(file.accountId, [file.id]));

  @override
  Future<void> upload(
    String name,
    Stream<List<int>> data,
    int size, {
    DocFile? folder,
    void Function(double done)? onProgress,
    UploadStop? stop,
  }) => _guarded(() async {
    final session = await _mailSession();
    if (size > session.maxUpload) {
      throw const DocsFailure(DocsProblem.tooLarge);
    }
    final cancel = CancelToken();
    stop?.onStop = cancel.cancel;
    if (stop?.stopped ?? false) throw const DocsFailure(DocsProblem.stopped);
    // Sent to one's own storage; the file may then be made in a shared one.
    final sent = await _dio.requestUri<Map<String, dynamic>>(
      _own(session.uploadUrl, {'accountId': session.account}),
      data: data,
      cancelToken: cancel,
      onSendProgress: (done, _) =>
          onProgress?.call(size == 0 ? 1 : done / size),
      options: Options(
        method: 'POST',
        headers: {
          'Authorization': login,
          Headers.contentLengthHeader: size,
          Headers.contentTypeHeader: 'application/octet-stream',
        },
        followRedirects: false,
        receiveTimeout: const Duration(minutes: 2),
      ),
    );
    if (stop?.stopped ?? false) throw const DocsFailure(DocsProblem.stopped);
    await _set(folder?.accountId ?? session.account, {
      'create': {
        'new': {
          '@type': 'File',
          'name': name,
          'parentId': folder?.id,
          'blobId': sent.data!['blobId'],
        },
      },
    });
  });

  @override
  Future<Uint8List> download(DocFile file) => _guarded(() async {
    final session = await _mailSession();
    final answer = await _call(file.accountId, 'FileNode/get', {
      'ids': [file.id],
      'properties': ['id', 'blobId'],
    });
    final node = (answer['list'] as List).cast<Map>().firstOrNull;
    if (node == null) throw const DocsFailure(DocsProblem.notFound);
    final response = await _dio.requestUri<List<int>>(
      _own(session.downloadUrl, {
        'accountId': file.accountId,
        'blobId': node['blobId'] as String,
        'name': file.name,
        'type': 'application/octet-stream',
      }),
      options: Options(
        method: 'GET',
        headers: {'Authorization': login},
        responseType: ResponseType.bytes,
        followRedirects: false,
        receiveTimeout: const Duration(minutes: 5),
      ),
    );
    return Uint8List.fromList(response.data!);
  });

  @override
  Future<List<SharedFolder>> sharedWithMe() => _guarded(() async {
    // Asked again each time: what others share changes.
    _session = null;
    final session = await _mailSession();
    final shared = <SharedFolder>[];
    for (final MapEntry(key: account, value: owner) in session.others.entries) {
      final Map answer;
      try {
        answer = await _call(account, 'FileNode/get', {
          'ids': null,
          'properties': ['id', 'parentId', '@type', 'name', 'myRights'],
        });
      } on DocsFailure catch (failure) {
        // Something else of theirs is shared, no files.
        if (failure.problem == DocsProblem.notFound) continue;
        rethrow;
      }
      final readable = {
        for (final node in (answer['list'] as List).cast<Map>())
          if (node['@type'] == 'Directory' &&
              (node['myRights'] as Map?)?['mayRead'] == true)
            node['id'] as String: node,
      };
      for (final node in readable.values) {
        if (readable.containsKey(node['parentId'])) continue;
        shared.add(
          SharedFolder(
            owner: owner.split('@').first,
            folder: DocFile(
              id: node['id'] as String,
              accountId: account,
              name: node['name'] as String,
              isFolder: true,
              rights: _rights(node['myRights']),
            ),
          ),
        );
      }
    }
    return shared..sort((a, b) {
      final order = a.owner.compareTo(b.owner);
      return order != 0 ? order : _foldersThenNames(a.folder, b.folder);
    });
  });

  @override
  Future<List<Share>> people(DocFile folder) => _guarded(() async {
    final answer = await _call(folder.accountId, 'FileNode/get', {
      'ids': [folder.id],
      'properties': ['id', 'shareWith'],
    });
    final node = (answer['list'] as List).cast<Map>().firstOrNull;
    if (node == null) throw const DocsFailure(DocsProblem.notFound);
    final numbers = await _numbers.read();
    return [
      for (final MapEntry(key: id, value: may)
          in (node['shareWith'] as Map? ?? const {})
              .cast<String, Map>()
              .entries)
        Share(
          id: id,
          number: numbers[id],
          level:
              may['mayModifyContent'] == true || may['mayAddChildren'] == true
              ? ShareLevel.edit
              : ShareLevel.view,
        ),
    ];
  });

  @override
  Future<void> share(DocFile folder, String number, ShareLevel level) =>
      _guarded(() async {
        final session = await _mailSession();
        final [mine, domain] = session.name.split('@');
        if (number == mine) throw const DocsFailure(DocsProblem.yourself);
        final person = await _lookUp(session, '$number@$domain');
        try {
          await setLevel(folder, person, level);
        } on DocsFailure catch (failure) {
          // The only thing the mail server can object to here is one more.
          if (failure.problem != DocsProblem.badName) rethrow;
          throw const DocsFailure(DocsProblem.tooManyPeople);
        }
        await _numbers.save(person, number);
      });

  /// The mail server's id for [address]. Sharing by address replaces everyone
  /// a folder has, so it is done on an empty folder of its own.
  Future<String> _lookUp(_Session session, String address) async {
    final random = Random.secure();
    final name =
        '$_helper${List.generate(6, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
    final helper = await _makeFolder(session.account, name, null);
    try {
      await _dio.requestUri<String>(
        mail.resolve('/dav/file/${Uri.encodeComponent(session.name)}/$name/'),
        data:
            '<D:acl xmlns:D="DAV:"><D:ace><D:principal>'
            '<D:href>/dav/pal/${Uri.encodeComponent(address)}/</D:href>'
            '</D:principal><D:grant><D:privilege><D:read/></D:privilege>'
            '</D:grant></D:ace></D:acl>',
        options: Options(
          method: 'ACL',
          headers: {'Authorization': login},
          contentType: 'application/xml',
          responseType: ResponseType.plain,
          followRedirects: false,
          sendTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 30),
        ),
      );
      final answer = await _call(session.account, 'FileNode/get', {
        'ids': [helper],
        'properties': ['id', 'shareWith'],
      });
      final node = (answer['list'] as List).cast<Map>().firstWhere(
        (node) => node['id'] == helper,
      );
      return (node['shareWith'] as Map).keys.single as String;
    } on DioException catch (error) {
      throw DocsFailure(switch (error.response?.statusCode) {
        403 => DocsProblem.notOnNumberInbox,
        429 => DocsProblem.tooManyTries,
        _ => _problem(error.response),
      });
    } finally {
      // A failure to remove it must not hide why sharing failed.
      await _remove(session.account, [helper]).catchError((_) {});
    }
  }

  @override
  Future<void> setLevel(DocFile folder, String person, ShareLevel level) {
    final edit = level == ShareLevel.edit;
    return _guarded(
      () => _change(folder, {
        'shareWith/$person': {
          'mayRead': true,
          'mayAddChildren': edit,
          'mayRename': edit,
          'mayModifyContent': edit,
        },
      }),
    );
  }

  @override
  Future<void> stopSharing(DocFile folder, String person) =>
      _guarded(() => _change(folder, {'shareWith/$person': null}));

  Future<String> _makeFolder(
    String account,
    String name,
    String? parent,
  ) async {
    final result = await _set(account, {
      'create': {
        'new': {'@type': 'Directory', 'name': name, 'parentId': parent},
      },
    });
    return ((result['created'] as Map)['new'] as Map)['id'] as String;
  }

  Future<void> _change(DocFile file, Map<String, Object?> change) =>
      _set(file.accountId, {
        'update': {file.id: change},
      });

  Future<void> _remove(String account, List<String> ids) =>
      _set(account, {'destroy': ids, 'onDestroyRemoveChildren': true});

  Future<Map> _set(String account, Map<String, Object?> change) async {
    final result = await _call(account, 'FileNode/set', change);
    for (final refused in ['notCreated', 'notUpdated', 'notDestroyed']) {
      final why = (result[refused] as Map?)?.values.firstOrNull;
      if (why == null) continue;
      throw DocsFailure(switch ((why as Map)['type']) {
        'alreadyExists' => DocsProblem.nameTaken,
        'forbidden' => DocsProblem.readOnly,
        'notFound' => DocsProblem.notFound,
        'overQuota' => DocsProblem.storageFull,
        'tooLarge' => DocsProblem.tooLarge,
        'invalidProperties' => DocsProblem.badName,
        _ => DocsProblem.unavailable,
      });
    }
    return result;
  }

  /// [template] with its values, on our mail server whatever host it names.
  Uri _own(String template, Map<String, String> values) {
    var filled = template;
    for (final MapEntry(:key, :value) in values.entries) {
      filled = filled.replaceAll('{$key}', Uri.encodeComponent(value));
    }
    final url = Uri.parse(filled);
    return mail.resolveUri(
      Uri(path: url.path, query: url.hasQuery ? url.query : null),
    );
  }

  static int _foldersThenNames(DocFile a, DocFile b) {
    if (a.isFolder != b.isFolder) return a.isFolder ? -1 : 1;
    final order = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    return order != 0 ? order : a.name.compareTo(b.name);
  }

  @override
  Future<OpenedDocument> open(DocFile file) => _guarded(
    () => _document('/v1/documents/open', file.name, {
      'accountId': file.accountId,
      'fileId': file.id,
    }),
  );

  @override
  Future<OpenedDocument> create(DocType type, String name, [DocFile? folder]) =>
      _guarded(
        () async => _document('/v1/documents', _withEnding(name, type), {
          'accountId': folder?.accountId ?? (await _mailSession()).account,
          'parentId': folder?.id,
          'name': name,
          'type': type.name,
        }),
      );

  /// The name the service gives the new document.
  static String _withEnding(String name, DocType type) =>
      name.toLowerCase().endsWith('.${type.name}')
      ? name
      : '$name.${type.name}';

  Future<OpenedDocument> _document(
    String path,
    String name,
    Map<String, Object?> body,
  ) async {
    final answer = await _request(documents.resolve(path), body);
    final editor = Uri.parse(answer['editorUrl'] as String);
    // The token is posted there, so it has to be our own editor.
    if (editor.origin != documents.origin || editor.userInfo.isNotEmpty) {
      throw const DocsFailure(DocsProblem.unavailable);
    }
    return OpenedDocument(
      file: DocFile(
        id: answer['fileId'] as String,
        accountId: answer['accountId'] as String,
        name: name,
      ),
      editorUrl: editor,
      accessToken: answer['accessToken'] as String,
      expires: DateTime.fromMillisecondsSinceEpoch(
        answer['accessTokenTtl'] as int,
      ),
      readOnly: answer['readOnly'] as bool,
    );
  }

  Future<_Session> _mailSession() async {
    if (_session case final session?) return session;
    final answer = await _request(mail.resolve('/jmap/session'));
    final own = (answer['primaryAccounts'] as Map)[_fileNode] as String;
    final accounts = (answer['accounts'] as Map).cast<String, Map>();
    return _session = _Session(
      account: own,
      name: accounts[own]!['name'] as String,
      // Only the path: the login goes to the configured server and no other.
      api: mail.resolve(Uri.parse(answer['apiUrl'] as String).path),
      uploadUrl: answer['uploadUrl'] as String,
      downloadUrl: answer['downloadUrl'] as String,
      maxUpload:
          (answer['capabilities']
                  as Map)['urn:ietf:params:jmap:core']['maxSizeUpload']
              as int,
      others: {
        for (final MapEntry(:key, :value) in accounts.entries)
          if (key != own) key: value['name'] as String,
      },
    );
  }

  Future<Map> _call(
    String account,
    String method,
    Map<String, Object?> arguments,
  ) async {
    final answer = await _request((await _mailSession()).api, {
      'using': ['urn:ietf:params:jmap:core', _fileNode],
      'methodCalls': [
        [
          method,
          {'accountId': account, ...arguments},
          '0',
        ],
      ],
    });
    final [name, result as Map, _] =
        (answer['methodResponses'] as List).single as List;
    if (name != 'error') return result;
    throw DocsFailure(
      const {'notFound', 'accountNotFound'}.contains(result['type'])
          ? DocsProblem.notFound
          : DocsProblem.unavailable,
    );
  }

  Future<Map<String, dynamic>> _request(Uri url, [Object? body]) async {
    final response = await _dio.requestUri<Map<String, dynamic>>(
      url,
      data: body,
      options: Options(
        method: body == null ? 'GET' : 'POST',
        headers: {'Authorization': login},
        // A redirect could name another host.
        followRedirects: false,
        sendTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
      ),
    );
    return response.data!;
  }

  /// Every failure as a [DocsFailure], without the request in it.
  static Future<T> _guarded<T>(Future<T> Function() work) async {
    try {
      return await work();
    } on DocsFailure {
      rethrow;
    } on DioException catch (error) {
      if (CancelToken.isCancel(error)) {
        throw const DocsFailure(DocsProblem.stopped);
      }
      throw DocsFailure(_problem(error.response));
    } catch (_) {
      // Not the answer of our servers.
      throw const DocsFailure(DocsProblem.unavailable);
    }
  }

  static DocsProblem _problem(Response? response) =>
      switch (response?.statusCode) {
        null => DocsProblem.offline,
        400 => DocsProblem.badName,
        401 => DocsProblem.signedOut,
        // Without our error it is the mail server, refusing this address.
        403 when response?.data is Map && response!.data['error'] != null =>
          DocsProblem.readOnly,
        404 => DocsProblem.notFound,
        409 => DocsProblem.nameTaken,
        413 => DocsProblem.tooLarge,
        415 => DocsProblem.unsupported,
        _ => DocsProblem.unavailable,
      };
}

class _Session {
  const _Session({
    required this.account,
    required this.name,
    required this.api,
    required this.uploadUrl,
    required this.downloadUrl,
    required this.maxUpload,
    required this.others,
  });

  /// One's own storage, and its address.
  final String account;
  final String name;
  final Uri api;
  final String uploadUrl;
  final String downloadUrl;
  final int maxUpload;

  /// The addresses of those who shared something, by their account.
  final Map<String, String> others;
}

/// Kept only while the store lives.
class _Forgotten implements SharedNumbers {
  final _numbers = <String, String>{};

  @override
  Future<Map<String, String>> read() async => _numbers;

  @override
  Future<void> save(String id, String number) async => _numbers[id] = number;
}
