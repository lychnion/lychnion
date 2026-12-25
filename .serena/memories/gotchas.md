# Gotchas (not in the docs)

- Material widgets come from `package:material_ui` (moved out of the Flutter SDK in 3.47),
  which also brings cupertino_ui. Localisation delegates are in
  `lib/app/text_delegates.dart` (`appTextDelegates`); use that list in
  tests that pump `MaterialApp`.
- Generated l10n files carry `// ignore_for_file: deprecated_member_use`
  via the header in `l10n.yaml`; keep it when regenerating.
- The answer card renders in the answer's language, not the UI language:
  widget tests with a Japanese answer must look for Japanese text.
- Upgrading the map stack past vector_map_tiles_pmtiles 1.5.0 is blocked:
  1.5.2 needs pmtiles ^1.3, which needs `archive` 3, while llamadart needs
  `archive` 4. Check that before proposing a map library upgrade.
- `flutter_edge_ai_llama` sets the llamadart minor version (0.4.0: 0.30.x),
  and `llamadart_llama_cpp_flutter` must match it. Upgrade
  `flutter_edge_ai`, `_llama` and `_litertlm` together: each allows only a
  narrow range of the core.
- `lib/base/watched_socket.dart` relies on HttpServer reading on while a
  request is answered; `base_limits_test` guards that across Dart updates.
