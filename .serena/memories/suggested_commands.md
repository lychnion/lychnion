# Commands

Main commands (run, test, local download server, asset tools): see
`docs/development.md`. What CI checks: `.github/workflows/ci.yml`.

Not written down elsewhere:
- CI checks the app with Flutter 3.50 and `packages/*` with Dart 3.14, so
  `dart format` from Flutter 3.50 matches both.
- The packages keep `sdk: ^3.12.2`: `lychnion-data` and `lychnion-studio`
  use them from Git and still build with Dart 3.12.2. One CI job analyzes
  and tests them on that version.
- Package tests run without Flutter: `cd packages/<name> && dart test`.
