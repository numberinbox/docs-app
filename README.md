# docs

The Docs tab of the NumberInbox app: the files of the signed-in mailbox, and a document editor.

- `HttpDocsStore` lists files from the mail server over JMAP, and opens and makes documents through the
  [documents service](https://github.com/numberinbox/documents).
- `DocsApp` has the screens. The editor is Collabora's page in a web view, which stays on the editor's own address.

`test/app-api.json` is a copy of the service's own contract file. Copy it again when the service's answers change.

```bash
flutter test
dart analyze --fatal-infos lib test
```

The app that uses it is [superapp](https://github.com/numberinbox/superapp).

## License

AGPL-3.0, see [LICENSE](LICENSE).
