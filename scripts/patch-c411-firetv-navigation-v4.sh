#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
# Unofficial C411 Fire TV adaptation; modifications dated 2026-12-31.
# TV navigation v4: video transport keys (OK, Play/Pause, FF/RW).
set -euo pipefail
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
phase="${1:-build}"
case "$phase" in patch|test|build) ;; *) die 'usage: bash patch-c411-firetv-navigation-v4.sh [patch|test|build]';; esac
work="$HOME/c411-firetv-build-0360"
src="$work/source/c411-app"
expected=d38d9643a1ed118228645088c613d7fe593b17aec620dd0a2be9c1e3e44b83f8
[[ -f "$work/source-ready.sha256" && "$(cat "$work/source-ready.sha256")" == "$expected" ]] || die 'wrong source workspace'
[[ -s "$work/build-firetv-nav3.sh" && -s "$work/c411-beta-v0.36.0-firetv-nav3-armeabi-v7a.apk" ]] || die 'verified navigation v3 build not found'
cd "$src"

python3 - "$work" <<'PY'
from pathlib import Path
import sys

root = Path.cwd()
work = Path(sys.argv[1])
backups = work / 'firetv-nav4-backups'
changes = {}

def replace(file, old, new):
    p = root / file
    data = changes.get(p, p.read_text())
    if data.count(new) == 1:
        return
    if data.count(old) != 1:
        raise SystemExit(f'Unexpected source in {file}; no changes written.')
    changes[p] = data.replace(old, new, 1)

def add(file, data):
    p = root / file
    if p.exists():
        if p.read_text() != data:
            raise SystemExit(f'Unexpected existing file {file}; no changes written.')
        return
    changes[p] = data

f = 'lib/features/media/utils/video_keys.dart'
replace(f, 'enum VideoKeyCommand {\n  playPause,',
        'enum VideoKeyCommand {\n  playPause,\n  play,\n  pause,')
replace(f, '  required bool isMac,\n  bool shift = false,',
        '  required bool isMac,\n  bool fireTv = false,\n  bool shift = false,')
replace(f, '  final platformKey = isMac ? _macDelayKeys[key] : _otherDelayKeys[key];',
        '''  // The TV remote has no Space bar. Keep desktop bindings unchanged.
  // Distinguish discrete Play/Pause events from a toggle; both wake the
  // existing video session and preserve its fade and member-intent logic.
  if (fireTv) {
    final remote = switch (key) {
      LogicalKeyboardKey.select ||
      LogicalKeyboardKey.enter ||
      LogicalKeyboardKey.numpadEnter ||
      LogicalKeyboardKey.mediaPlayPause => VideoKeyCommand.playPause,
      LogicalKeyboardKey.mediaPlay => VideoKeyCommand.play,
      LogicalKeyboardKey.mediaPause => VideoKeyCommand.pause,
      LogicalKeyboardKey.mediaRewind => VideoKeyCommand.seekBack,
      LogicalKeyboardKey.mediaFastForward => VideoKeyCommand.seekForward,
      _ => null,
    };
    if (remote != null) return remote;
  }
  final platformKey = isMac ? _macDelayKeys[key] : _otherDelayKeys[key];''')

f = 'lib/features/media/widgets/video_keyboard_scope.dart'
replace(f, "import 'package:c411_app/features/media/utils/mpv_sync_delays.dart';",
        "import 'package:c411_app/features/media/utils/mpv_playlist.dart' show resumeOnPlayer, pauseOnPlayer;\n"
        "import 'package:c411_app/features/media/utils/mpv_sync_delays.dart';")
replace(f, "import 'package:c411_app/shared/widgets/patching/patchable.dart';",
        "import 'package:c411_app/shared/widgets/fire_tv_mode.dart';\n"
        "import 'package:c411_app/shared/widgets/patching/patchable.dart';")
replace(f, '      isMac: _isMac,\n      shift: keyboard.isShiftPressed,',
        '      isMac: _isMac,\n      fireTv: c411FireTvMode,\n      shift: keyboard.isShiftPressed,')
replace(f, '''      case VideoKeyCommand.playPause:
        session.playOrPause();
      case VideoKeyCommand.fullscreen:''',
        '''      case VideoKeyCommand.playPause:
        session.playOrPause();
      case VideoKeyCommand.play:
        if (player == null) return;
        session.noteMemberGesture(play: true);
        unawaited(resumeOnPlayer(player, fadeIn: kVideoFadeIn));
      case VideoKeyCommand.pause:
        if (player == null) return;
        session.noteMemberGesture(play: false);
        unawaited(pauseOnPlayer(player, fadeOut: kVideoFadeOut));
      case VideoKeyCommand.fullscreen:''')

add('test/features/media/widgets/fire_tv_video_remote_local_test.dart', """import 'package:c411_app/features/media/providers/video_session_controller.dart';
import 'package:c411_app/features/media/utils/video_keys.dart';
import 'package:c411_app/features/media/video_session/video_session.dart';
import 'package:c411_app/features/media/widgets/video_keyboard_scope.dart';
import 'package:c411_app/services/media/media_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../_support/pump_shell.dart';
import '../../../_support/pump_widget.dart';
import '../../../_support/video_session_builder.dart';

void main() {
  test('TV select and dedicated transport keys map to native commands', () {
    VideoKeyCommand? resolve(LogicalKeyboardKey key) =>
        resolveVideoKey(key, isMac: false, fireTv: true);
    for (final key in [
      LogicalKeyboardKey.select, LogicalKeyboardKey.enter,
      LogicalKeyboardKey.numpadEnter, LogicalKeyboardKey.mediaPlayPause,
    ]) {
      expect(resolve(key), VideoKeyCommand.playPause);
    }
    expect(resolve(LogicalKeyboardKey.mediaPlay), VideoKeyCommand.play);
    expect(resolve(LogicalKeyboardKey.mediaPause), VideoKeyCommand.pause);
    expect(resolve(LogicalKeyboardKey.mediaRewind), VideoKeyCommand.seekBack);
    expect(resolve(LogicalKeyboardKey.mediaFastForward), VideoKeyCommand.seekForward);
    expect(resolve(LogicalKeyboardKey.arrowLeft), VideoKeyCommand.seekBack);
    expect(resolve(LogicalKeyboardKey.arrowRight), VideoKeyCommand.seekForward);
    expect(repeatsWhileHeld(VideoKeyCommand.playPause), isFalse);
    expect(repeatsWhileHeld(VideoKeyCommand.play), isFalse);
    expect(repeatsWhileHeld(VideoKeyCommand.pause), isFalse);
  });

  test('remote keys do not alter non-TV shortcuts or modified chords', () {
    expect(resolveVideoKey(LogicalKeyboardKey.enter, isMac: false), isNull);
    expect(resolveVideoKey(LogicalKeyboardKey.select, isMac: false), isNull);
    expect(resolveVideoKey(LogicalKeyboardKey.select,
        isMac: false, fireTv: true, primary: true), isNull);
    expect(resolveVideoKey(LogicalKeyboardKey.enter,
        isMac: false, fireTv: true, shift: true), isNull);
  });

  group('remote keys on the video route', () {
  late FakePlayerFactory factory;
  late VideoSession session;

  setUp(() {
    factory = FakePlayerFactory();
    session = buildVideoSession(
      '/c411-test/film.mkv',
      title: 'Film',
      players: factory,
      mediaSession: MediaSession(),
    );
  });
  tearDown(() => session.dispose());

  int pauses() =>
      factory.last.calls.where((c) => c == FakePlayerCall.pause).length;

  Future<ProviderContainer> pumpScope(WidgetTester tester, {Widget? below}) async {
    await tester.runAsync(session.start);
    final container = await pumpWidgetUnderTest(
      tester,
      Column(children: [
        Expanded(child: VideoKeyboardScope(
          isMac: false,
          onEscape: () {},
          child: const SizedBox.expand(),
        )),
        ?below,
      ]),
      playerFactory: factory,
      overrides: [
        videoSessionControllerProvider.overrideWith(
          () => HandedVideoSession(session),
        ),
      ],
      settle: false,
    );
    await pumpFrames(tester, frames: 2);
    return container;
  }

  testWidgets('remote OK pauses the real session once even when held',
      (tester) async {
    final container = await pumpScope(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select,
        physicalKey: PhysicalKeyboardKey.enter);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select,
        physicalKey: PhysicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select,
        physicalKey: PhysicalKeyboardKey.enter);
    await tester.pump();
    expect(pauses(), 1);
    final playsBefore = factory.last.calls.where((c) => c == FakePlayerCall.play).length;
    await tester.sendKeyEvent(LogicalKeyboardKey.select,
        physicalKey: PhysicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 100));
    expect(factory.last.calls.where((c) => c == FakePlayerCall.play).length,
        greaterThan(playsBefore));
    await unmountShell(tester, container);
  });

  testWidgets('dedicated Play/Pause reaches the actual video session',
      (tester) async {
    final container = await pumpScope(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.mediaPlayPause,
        physicalKey: PhysicalKeyboardKey.space);
    await tester.pump();
    expect(pauses(), 1);
    await unmountShell(tester, container);
  });

  testWidgets('the remote leaves a focused text field and a popup alone',
      (tester) async {
    final container = await pumpScope(tester,
      below: const SizedBox(width: 200, child: TextField(autofocus: true)));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select,
        physicalKey: PhysicalKeyboardKey.enter);
    await tester.pump();
    expect(pauses(), 0);
    final context = tester.element(find.byType(VideoKeyboardScope));
    Navigator.of(context)
        .push<void>(MaterialPageRoute<void>(builder: (_) => const SizedBox()));
    await pumpFrames(tester, frames: 12);
    await tester.sendKeyEvent(LogicalKeyboardKey.mediaPlayPause,
        physicalKey: PhysicalKeyboardKey.space);
    expect(pauses(), 0);
    await unmountShell(tester, container);
  });
  });
}
""")

driver = (work / 'build-firetv-nav3.sh').read_text()
driver_changes = [
    ('test/fire_tv_navigation_v3_local_test.dart\n',
     'test/fire_tv_navigation_v3_local_test.dart test/features/media/widgets/fire_tv_video_remote_local_test.dart\n'),
    ('c411-beta-v0.36.0-firetv-nav3-armeabi-v7a.apk',
     'c411-beta-v0.36.0-firetv-nav4-armeabi-v7a.apk'),
    ('c411-firetv-nav3-aligned-unsigned.apk',
     'c411-firetv-nav4-aligned-unsigned.apk'),
]
for old, new in driver_changes:
    if driver.count(old) != 1:
        raise SystemExit(f'Unexpected v3 build driver anchor: {old!r}; no changes written.')
    driver = driver.replace(old, new, 1)

for p, content in changes.items():
    if p.exists():
        backup = backups / p.relative_to(root)
        if not backup.exists():
            backup.parent.mkdir(parents=True, exist_ok=True)
            backup.write_bytes(p.read_bytes())
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(content)
    print('Patched:', p.relative_to(root))
if not changes:
    print('TV navigation v4 source patch already applied.')
(work / 'build-firetv-nav4.sh').write_text(driver)
PY

[[ "$phase" != patch ]] || exit 0
bash "$work/build-firetv-nav4.sh" "$phase"
