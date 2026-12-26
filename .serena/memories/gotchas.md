# Gotchas (not in the docs)

- Material widgets come from `package:material_ui` (moved out of the Flutter SDK in 3.47),
  which also brings cupertino_ui. Localisation delegates are in
  `lib/app/text_delegates.dart` (`appTextDelegates`); use that list in
  tests that pump `MaterialApp`.
- Generated l10n files carry `// ignore_for_file: deprecated_member_use`
  via the header in `l10n.yaml`; keep it when regenerating.
- The answer card renders in the answer's language, not the UI language:
  widget tests with a Japanese answer must look for Japanese text.
- `flutter_map_vector_tiles` reloads all tiles when it gets a new `Theme` or
  `TileProviders` object: keep them between builds (`map_screen.dart`).
  `lib/map/mvt_check.dart` follows how its decoder reads geometry; compare
  them when upgrading it.
- `flutter_edge_ai_llama` sets the llamadart minor version (0.4.0: 0.30.x),
  and `llamadart_llama_cpp_flutter` must match it. Upgrade
  `flutter_edge_ai`, `_llama` and `_litertlm` together: each allows only a
  narrow range of the core.
- `lib/base/watched_socket.dart` relies on HttpServer reading on while a
  request is answered; `base_limits_test` guards that across Dart updates.
