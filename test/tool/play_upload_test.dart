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
  'name': '0.1.0+7',
  'status': 'draft',
  'versionCodes': ['7'],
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
    stub('gcloud', r'echo gcloud >> "$STUB_DIR/calls"; echo user-token');
    // Logs "METHOD URL", the token of each call, the uploaded file and, for
    // the track, the JSON that was sent.
    stub('curl', r'''
method="" data="" url="" auth=""
while [ $# -gt 0 ]; do
  case "$1" in
    -X) method="$2"; shift ;;
    -d) data="$2"; shift ;;
    -H) case "$2" in @*) auth="$(cat "${2#@}")" ;; esac; shift ;;
    --data-binary) printf '%s' "$2" > "$STUB_DIR/uploaded"; shift ;;
    -w) shift ;;
    -*) ;;
    *) url="$1" ;;
  esac
  shift
done
echo "$method $url" >> "$STUB_DIR/calls"
echo "$auth ${url##*/}" >> "$STUB_DIR/tokens"
if [ -n "${STUB_CUT:-}" ] && [[ "$method $url" == *"$STUB_CUT"* ]]; then
  printf '{"track":"internal","rel\n200'; exit "${STUB_CUT_EXIT:-18}"
fi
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
    final uploaded = File('${dir.path}/uploaded').readAsStringSync();
    expect(uploaded, '@dist/lychnion-0.1.0+7.aab');
    // Only the request for the service account's token uses the user's own.
    final tokens = File('${dir.path}/tokens').readAsLinesSync();
    expect(tokens.first, startsWith('Authorization: Bearer user-token '));
    for (final line in tokens.skip(1)) {
      expect(line, startsWith('Authorization: Bearer sa-token '));
    }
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
    expect(
      calls().last,
      endsWith('/edits/e1:commit?changesInReviewBehavior=ERROR_IF_IN_REVIEW'),
    );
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

  test('--publish-draft refuses anything but the one expected draft', () {
    const newer = {
      'status': 'completed',
      'versionCodes': ['8'],
    };
    const other = {
      'status': 'draft',
      'versionCodes': ['5'],
    };
    for (final (releases, message) in [
      ([_live], 'There is no draft'),
      ([_draft, _draft], 'more than one draft'),
      ([_live, other], 'has version code 5'),
      ([newer, _draft], 'already have version code 8'),
    ]) {
      final result = run(['--publish-draft'], releases: releases);
      expect(result.exitCode, 1);
      expect(result.stderr, contains(message));
    }
    expect(calls().where((c) => c.contains(':commit')), isEmpty);
  });

  test('--check stays offline', () {
    expect(run(['--check']).exitCode, 0);
    expect(run(['--check'], env: {'STUB_SIGNER': 'AA:BB'}).exitCode, 1);
    expect(calls(), isEmpty);
  });

  test('refuses bad input before any network call', () {
    void refuses(
      List<String> args,
      String message, [
      Map<String, String> env = const {},
    ]) {
      final result = run(args, env: env);
      expect(result.exitCode, isNot(0), reason: '$args');
      expect(result.stderr, contains(message), reason: '$args');
    }

    const notes = ['--notes-ja', 'テスト'];
    refuses([], 'Japanese are required');
    refuses(['--notes-ja', ''], 'Japanese are required');
    refuses(['--notes-ja', 'あ' * 501], 'limited to 500');
    refuses(['--notes-ja', '--publish'], 'Upload the app bundle');
    refuses(['--publish-draft', '--notes-ja', ''], 'takes nothing else');
    refuses(['--publish-draft', '--publish'], 'takes nothing else');
    refuses(['--publish-draft', ''], 'path is empty');
    refuses(['--publish-draft', '--check'], 'only one of');
    refuses(['--check', '--publish'], 'only a bundle path');
    refuses([...notes, 'missing.aab'], 'No bundle at');
    refuses(['--unknown'], 'Unknown option');
    refuses(notes, 'not signed with', {'STUB_SIGNER': 'AA:BB'});
    refuses(notes, 'Set LYCHNION_PLAY', {'LYCHNION_PLAY_SERVICE_ACCOUNT': ''});
    expect(calls(), isEmpty);
  });

  test('never uploads a version testers already have or passed', () {
    for (final code in ['7', '8']) {
      final result = run(
        ['--publish', '--notes-ja', 'テスト'],
        releases: [
          {
            'status': 'completed',
            'versionCodes': [code],
          },
        ],
      );
      expect(result.exitCode, 1);
      expect(result.stderr, contains('already have version code $code'));
      expect(calls().where((c) => c.contains('/bundles')), isEmpty);
      expect(calls().where((c) => c.startsWith('PUT ')), isEmpty);
    }
  });

  test('a cut-off or odd answer never changes the track', () {
    for (final exit in ['18', '0']) {
      final result = run(
        ['--notes-ja', 'テスト'],
        env: {'STUB_CUT': 'GET ', 'STUB_CUT_EXIT': exit},
      );
      expect(result.exitCode, isNot(0));
      expect(calls().where((c) => c.startsWith('PUT ')), isEmpty);
      expect(calls().where((c) => c.contains(':commit')), isEmpty);
    }
  });

  test('stops when there is no service account token', () {
    final result = run(
      ['--notes-ja', 'テスト'],
      env: {'STUB_FAIL': ':generateAccessToken'},
    );
    expect(result.exitCode, 1);
    expect(result.stderr, contains('Could not get a token'));
    expect(calls().where((c) => c.contains('androidpublisher')), isEmpty);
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
