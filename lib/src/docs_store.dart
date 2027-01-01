/// A file or folder of the signed-in person.
class DocFile {
  const DocFile({
    required this.id,
    required this.accountId,
    required this.name,
    this.isFolder = false,
    this.modified,
  });

  final String id;

  /// Whose storage it is in.
  final String accountId;
  final String name;
  final bool isFolder;
  final DateTime? modified;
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
}

/// Only the kind of problem: the request holds the login and must not be logged.
class DocsFailure implements Exception {
  const DocsFailure(this.problem);

  final DocsProblem problem;

  @override
  String toString() => 'DocsFailure(${problem.name})';
}

/// Where the documents are kept. Everything may throw a [DocsFailure].
abstract interface class DocsStore {
  /// What is in [folder], or at the top: folders first, then by name.
  Future<List<DocFile>> list([DocFile? folder]);

  Future<OpenedDocument> open(DocFile file);

  /// A new, empty document in [folder], or at the top.
  Future<OpenedDocument> create(DocType type, String name, [DocFile? folder]);
}
