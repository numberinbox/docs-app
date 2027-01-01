import 'package:collection/collection.dart';
import 'package:dio/dio.dart';
import 'package:numberinbox_docs/src/docs_store.dart';

const _fileNode = 'urn:ietf:params:jmap:filenode';

/// The most files the mail server describes in one answer.
const _atOnce = 500;

/// Files from the mail server at [mail]; opening them through the documents
/// service at [documents]. [login] goes to these two and nowhere else.
class HttpDocsStore implements DocsStore {
  HttpDocsStore(
    this._dio, {
    required this.mail,
    required this.documents,
    required this.login,
  });

  final Dio _dio;
  final Uri mail;
  final Uri documents;
  final String login;

  ({String account, Uri api})? _session;

  @override
  Future<List<DocFile>> list([DocFile? folder]) => _guarded(() async {
    final account = folder?.accountId ?? (await _mailSession()).account;
    final found = await _call(account, 'FileNode/query', {
      'filter': folder == null ? {'isTopLevel': true} : {'parentId': folder.id},
    });
    final ids = (found['ids'] as List).cast<String>();
    final files = <DocFile>[];
    for (final some in ids.slices(_atOnce)) {
      final answer = await _call(account, 'FileNode/get', {
        'ids': some,
        'properties': ['id', '@type', 'name', 'modified'],
      });
      for (final node in (answer['list'] as List).cast<Map>()) {
        final type = node['@type'];
        if (type != 'File' && type != 'Directory') continue;
        files.add(
          DocFile(
            id: node['id'] as String,
            accountId: account,
            name: node['name'] as String,
            isFolder: type == 'Directory',
            modified: DateTime.tryParse('${node['modified']}'),
          ),
        );
      }
    }
    return files..sort(_foldersThenNames);
  });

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

  Future<({String account, Uri api})> _mailSession() async {
    if (_session case final session?) return session;
    final answer = await _request(mail.resolve('/jmap/session'));
    return _session = (
      account: (answer['primaryAccounts'] as Map)[_fileNode] as String,
      // Only the path: the login goes to the configured server and no other.
      api: mail.resolve(Uri.parse(answer['apiUrl'] as String).path),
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
