// Runs tool/play_upload.sh with stand-ins for gcloud, curl and keytool, so
// nothing here can reach Google Play.
@TestOn('mac-os || linux')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _live = {
  'name': '0.1.0+6',
  'status': 'completed',
  'versionCodes': ['6'],
};
const _draft = {
  'name': '0.1.0+5',
  'status': 'draft',
  'versionCodes': ['5'],
};

void main() {
  late Directory dir;
  late String cert;

  void stub(String name, String body) {
    final file = File('${dir.path}/bin/$name')
      ..writeAsStringSync('#!/usr/bin/env bash\n$body\n');
    Process.runSync('chmod', ['+x', file.path]);
  }

  setUp(() {
    dir = Directory.systemTemp.createTempSync('play_upload');
    for (final d in ['bin', 'tool', 'dist']) {
      Directory('${dir.path}/$d').createSync();
    }
    File('tool/play_upload.sh').copySync('${dir.path}/tool/play_upload.sh');
    cert = File('tool/upload_cert_sha256.txt').readAsStringSync().trim();
    File('${dir.path}/tool/upload_cert_sha256.txt').writeAsStringSync(cert);
    File('${dir.path}/pubspec.yaml').writeAsStringSync('version: 0.1.0+7\n');
    File('${dir.path}/dist/lychnion-0.1.0+7.aab').writeAsStringSync('aab');
    stub('keytool', r'echo "  SHA256: $STUB_SIGNER"');
    stub('gcloud', 'echo user-token');
    // Logs "METHOD URL" and, for the track, the JSON that was sent.
    stub('curl', r'''
method="" data="" url=""
while [ $# -gt 0 ]; do
  case "$1" in
    -X) method="$2"; shift ;;
    -d) data="$2"; shift ;;
    -H|-w|--data-binary) shift ;;
    -*) ;;
    *) url="$1" ;;
  esac
  shift
done
echo "$method $url" >> "$STUB_DIR/calls"
if [ -n "${STUB_FAIL:-}" ] && [[ "$method $url" == *"$STUB_FAIL"* ]]; then
  printf '{"error":{"message":"refused"}}\n403'; exit 0
fi
case "$method $url" in
  *:generateAccessToken) out='{"accessToken":"sa-token"}' ;;
  "POST "*/edits) out='{"id":"e1"}' ;;
  "GET "*/tracks/internal) out="$STUB_TRACK" ;;
  "PUT "*/tracks/internal) printf '%s' "$data" > "$STUB_DIR/put"; out='{}' ;;
  *"/bundles?uploadType=media") out="{\"versionCode\":${STUB_CODE:-7}}" ;;
  *) out='{}' ;;
esac
printf '%s\n200' "$out"''');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  ProcessResult run(
    List<String> args, {
    List<Object> releases = const [],
    Map<String, String> env = const {},
  }) => Process.runSync(
    '${dir.path}/tool/play_upload.sh',
    args,
    environment: {
      'PATH': '${dir.path}/bin:${Platform.environment['PATH']}',
      'STUB_DIR': dir.path,
      'STUB_SIGNER': cert,
      'STUB_TRACK': jsonEncode({'track': 'internal', 'releases': releases}),
      'LYCHNION_PLAY_SERVICE_ACCOUNT': 'upload@example.test',
      ...env,
    },
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
  );

  List<String> calls() {
    final log = File('${dir.path}/calls');
    return log.existsSync() ? log.readAsLinesSync() : [];
  }

  List<dynamic> sentReleases() =>
      (jsonDecode(File('${dir.path}/put').readAsStringSync())
              as Map<String, dynamic>)['releases']
          as List<dynamic>;

  test('saves a draft and keeps the release testers have', () {
    final result = run(
      ['--notes-ja', 'テスト', '--notes-en', 'Test'],
      releases: [_live, _draft],
    );
    expect(result.exitCode, 0, reason: '${result.stderr}');
    final releases = sentReleases();
    expect(releases, hasLength(2));
    expect(releases.first, _live);
    expect(releases.last, {
      'name': '0.1.0+7',
      'versionCodes': ['7'],
      'status': 'draft',
      'releaseNotes': [
        {'language': 'ja-JP', 'text': 'テスト'},
        {'language': 'en-US', 'text': 'Test'},
      ],
    });
    expect(calls().last, endsWith('/edits/e1:commit'));
  });

  test('--publish replaces the release testers have', () {
    final result = run(['--publish', '--notes-ja', 'テスト'], releases: [_live]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    final release = sentReleases().single as Map<String, dynamic>;
    expect(release['name'], '0.1.0+7');
    expect(release['status'], 'completed');
  });

  test('--publish-draft publishes the one draft', () {
    final result = run(['--publish-draft'], releases: [_live, _draft]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(sentReleases(), [
      {..._draft, 'status': 'completed'},
    ]);
  });

  test('--publish-draft refuses no draft or several', () {
    for (final releases in [
      [_live],
      [_draft, _draft],
    ]) {
      expect(run(['--publish-draft'], releases: releases).exitCode, 1);
    }
    expect(calls().where((c) => c.contains(':commit')), isEmpty);
  });

  test('--check stays offline', () {
    expect(run(['--check']).exitCode, 0);
    expect(run(['--check'], env: {'STUB_SIGNER': 'AA:BB'}).exitCode, 1);
    expect(calls(), isEmpty);
  });

  test('refuses bad input before any network call', () {
    final cases = <List<String>>[
      [],
      ['--notes-ja', ''],
      ['--notes-ja', 'あ' * 501],
      ['--publish-draft', '--notes-ja', ''],
      ['--publish-draft', '--publish'],
      ['--publish-draft', ''],
      ['--publish-draft', '--check'],
      ['--check', '--publish'],
      ['--notes-ja', 'テスト', 'missing.aab'],
      ['--unknown'],
    ];
    for (final args in cases) {
      expect(run(args).exitCode, isNot(0), reason: '$args');
    }
    const notes = ['--notes-ja', 'テスト'];
    expect(run(notes, env: {'STUB_SIGNER': 'AA:BB'}).exitCode, 1);
    expect(run(notes, env: {'LYCHNION_PLAY_SERVICE_ACCOUNT': ''}).exitCode, 1);
    expect(calls(), isEmpty);
  });

  test('drops the edit when a step fails', () {
    const notes = ['--publish', '--notes-ja', 'テスト'];
    for (final env in [
      {'STUB_CODE': '3'},
      {'STUB_FAIL': '/bundles'},
      {'STUB_FAIL': 'GET '},
      {'STUB_FAIL': 'PUT '},
      {'STUB_FAIL': ':commit'},
    ]) {
      expect(run(notes, env: env).exitCode, isNot(0), reason: '$env');
      expect(calls().last, startsWith('DELETE '), reason: '$env');
    }
  });
}
