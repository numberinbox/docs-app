import 'dart:typed_data';

/// What the signed-in person may do with a file, or inside a folder.
class Rights {
  const Rights({
    this.add = false,
    this.change = false,
    this.rename = false,
    this.delete = false,
    this.share = false,
  });

  /// Everything, as in one's own storage.
  static const all = Rights(
    add: true,
    change: true,
    rename: true,
    delete: true,
    share: true,
  );

  final bool add;
  final bool change;
  final bool rename;
  final bool delete;
  final bool share;
}

/// A file or folder the signed-in person can see.
class DocFile {
  const DocFile({
    required this.id,
    required this.accountId,
    required this.name,
    this.isFolder = false,
    this.modified,
    this.rights = Rights.all,
  });

  final String id;

  /// Whose storage it is in.
  final String accountId;
  final String name;
  final bool isFolder;
  final DateTime? modified;
  final Rights rights;
}

/// A document the editor may open. [accessToken] is a secret: never log it.
class OpenedDocument {
  const OpenedDocument({
    required this.file,
    required this.editorUrl,
    required this.accessToken,
    required this.expires,
    required this.readOnly,
  });

  final DocFile file;
  final Uri editorUrl;
  final String accessToken;
  final DateTime expires;
  final bool readOnly;
}

enum DocType { docx, xlsx, pptx }

enum DocsProblem {
  offline,
  signedOut,
  readOnly,
  notFound,
  nameTaken,
  badName,
  tooLarge,
  unsupported,
  unavailable,
  storageFull,
  stopped,
  notOnNumberInbox,
  yourself,
  tooManyPeople,
  tooManyTries,
}

/// Only the kind of problem: the request holds the login and must not be logged.
class DocsFailure implements Exception {
  const DocsFailure(this.problem);

  final DocsProblem problem;

  @override
  String toString() => 'DocsFailure(${problem.name})';
}

/// May view, or also add, change and rename. Only the owner deletes: the mail
/// server's delete right would also delete the shared folder itself.
enum ShareLevel { view, edit }

/// One person a folder is shared with.
class Share {
  const Share({required this.id, required this.level, this.number});

  /// The mail server's name for the person. Means nothing to a reader.
  final String id;
  final ShareLevel level;

  /// Their number, when this phone shared with them.
  final String? number;
}

/// A folder someone else shared.
class SharedFolder {
  const SharedFolder({required this.owner, required this.folder});

  /// The owner's number.
  final String owner;
  final DocFile folder;
}

/// The numbers behind the people shared with, kept on the phone: the mail
/// server does not tell them.
abstract interface class SharedNumbers {
  Future<Map<String, String>> read();
  Future<void> save(String id, String number);
}

/// Stops an upload.
class UploadStop {
  bool get stopped => _stopped;
  bool _stopped = false;
  void Function()? onStop;

  void stop() {
    _stopped = true;
    onStop?.call();
  }
}

/// Where the documents are kept. Everything may throw a [DocsFailure].
abstract interface class DocsStore {
  /// What is in [folder], or at the top: folders first, then by name.
  Future<List<DocFile>> list([DocFile? folder]);

  Future<OpenedDocument> open(DocFile file);

  /// A new, empty document in [folder], or at the top.
  Future<OpenedDocument> create(DocType type, String name, [DocFile? folder]);

  Future<DocFile> createFolder(String name, [DocFile? folder]);

  Future<void> rename(DocFile file, String name);

  /// Into [folder] of the same owner, or to the top.
  Future<void> move(DocFile file, DocFile? folder);

  /// For good, with everything in a folder.
  Future<void> delete(DocFile file);

  Future<void> upload(
    String name,
    Stream<List<int>> data,
    int size, {
    DocFile? folder,
    void Function(double done)? onProgress,
    UploadStop? stop,
  });

  Future<Uint8List> download(DocFile file);

  Future<List<SharedFolder>> sharedWithMe();

  Future<List<Share>> people(DocFile folder);

  /// [number] in international form, as `+` and digits.
  Future<void> share(DocFile folder, String number, ShareLevel level);

  Future<void> setLevel(DocFile folder, String person, ShareLevel level);

  Future<void> stopSharing(DocFile folder, String person);
}
