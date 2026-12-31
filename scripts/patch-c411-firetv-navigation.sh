#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
# Unofficial C411 Fire TV adaptation; modifications dated 2026-12-31.
# Incremental TV navigation experiment for the locally built C411 0.36.0 beta.
# Run on the C411 Debian development VM. No changes to the ROCK or installed APK.
set -euo pipefail
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
phase="${1:-build}"
case "$phase" in patch|test|build) ;; *) die 'usage: bash patch-c411-firetv-navigation.sh [patch|test|build]';; esac
work="$HOME/c411-firetv-build-0360"
src="$work/source/c411-app"
expected=d38d9643a1ed118228645088c613d7fe593b17aec620dd0a2be9c1e3e44b83f8
[[ -f "$work/source-ready.sha256" && "$(cat "$work/source-ready.sha256")" == "$expected" ]] || die 'wrong source workspace'
[[ -f "$src/.fvmrc" ]] || die 'source missing'
cd "$src"

python3 - "$work" <<'PY'
from pathlib import Path
import sys

root = Path.cwd()
backups = Path(sys.argv[1]) / 'firetv-nav-backups'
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

def import_tv(file):
    first = (root / file).read_text().splitlines()[0]
    replace(file, first + '\n',
            first + "\nimport 'package:c411_app/shared/widgets/fire_tv_mode.dart';\n")

add('lib/shared/widgets/fire_tv_mode.dart', """// Local experiment: opt in only at build time.
const bool c411FireTvMode = bool.fromEnvironment('C411_FIRE_TV');
""")

# One place to keep remote focus distinct from actual keyboard editing.
add('lib/shared/widgets/fire_tv_text_gate.dart', """import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

typedef FireTvFieldBuilder = Widget Function(
  FocusNode node,
  bool locked,
  VoidCallback activate,
  VoidCallback finishEditing,
);

/// Keeps the real field and its controller, but delays IME attachment until
/// the remote's OK button (or an explicit pointer tap) is used.
class FireTvTextGate extends StatefulWidget {
  const FireTvTextGate({
    super.key,
    this.focusNode,
    required this.enabled,
    this.readOnly = false,
    required this.builder,
  });

  final FocusNode? focusNode;
  final bool enabled;
  final bool readOnly;
  final FireTvFieldBuilder builder;

  @override
  State<FireTvTextGate> createState() => _FireTvTextGateState();
}

class _FireTvTextGateState extends State<FireTvTextGate>
    with WidgetsBindingObserver {
  final FocusNode _ownFocus = FocusNode(debugLabel: 'Fire TV text field');
  late FocusNode _focus;
  bool _editing = false;
  bool _sawKeyboard = false;

  @override
  void initState() {
    super.initState();
    _focus = widget.focusNode ?? _ownFocus;
    _focus.addListener(_onFocusChange);
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addEarlyKeyEventHandler(_onKey);
  }

  @override
  void didUpdateWidget(covariant FireTvTextGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      _focus.removeListener(_onFocusChange);
      _focus = widget.focusNode ?? _ownFocus;
      _focus.addListener(_onFocusChange);
      _editing = false;
      _sawKeyboard = false;
    }
    if (!widget.enabled || widget.readOnly) {
      _editing = false;
      _sawKeyboard = false;
    }
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_onKey);
    WidgetsBinding.instance.removeObserver(this);
    _focus.removeListener(_onFocusChange);
    _ownFocus.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (!_focus.hasPrimaryFocus) _finish();
  }

  void _finish() {
    if (!mounted || !_editing) return;
    setState(() {
      _editing = false;
      _sawKeyboard = false;
    });
  }

  void _activate() {
    if (!widget.enabled || widget.readOnly || _editing) return;
    setState(() {
      _editing = true;
      _sawKeyboard = false;
    });
    _focus.requestFocus();
    // Wait until the same EditableText is rebuilt as writable.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_editing || !_focus.hasPrimaryFocus) return;
      EditableTextState? editor;
      void visit(Element element) {
        if (editor != null) return;
        if (element is StatefulElement && element.state is EditableTextState) {
          editor = element.state as EditableTextState;
          return;
        }
        element.visitChildren(visit);
      }
      context.visitChildElements(visit);
      editor?.requestKeyboard();
    });
  }

  @override
  void didChangeMetrics() {
    if (!_editing || !mounted) return;
    // Android removes the IME inset when Back closes the system keyboard.
    final visible = View.of(context).viewInsets.bottom > 0;
    if (visible) {
      _sawKeyboard = true;
    } else if (_sawKeyboard) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _editing && View.of(context).viewInsets.bottom == 0) {
          _finish();
        }
      });
    }
  }

  KeyEventResult _onKey(KeyEvent event) {
    if (!_focus.hasPrimaryFocus || !widget.enabled) {
      return KeyEventResult.ignored;
    }
    if (_editing) {
      // The IME and original editing shortcuts keep all their keys.
      if (event is KeyDownEvent &&
          event.logicalKey == LogicalKeyboardKey.escape) {
        _finish();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final direction = switch (key) {
      LogicalKeyboardKey.arrowLeft => TraversalDirection.left,
      LogicalKeyboardKey.arrowRight => TraversalDirection.right,
      LogicalKeyboardKey.arrowUp => TraversalDirection.up,
      LogicalKeyboardKey.arrowDown => TraversalDirection.down,
      _ => null,
    };
    if (direction != null) {
      if (event is KeyDownEvent || event is KeyRepeatEvent) {
        _focus.focusInDirection(direction);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space) {
      if (event is KeyDownEvent) _activate();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(_focus, !_editing, _activate, _finish);
}
""")

f = 'lib/shared/widgets/app_text_field.dart'
import_tv(f)
replace(f, "import 'package:c411_app/shared/widgets/fire_tv_mode.dart';\n",
        "import 'package:c411_app/shared/widgets/fire_tv_mode.dart';\n"
        "import 'package:c411_app/shared/widgets/fire_tv_text_gate.dart';\n")
replace(f, '    TextField fieldFor(FocusNode? node) => TextField(',
        '''    TextField fieldFor(
      FocusNode? node, {
      bool tvLocked = false,
      VoidCallback? tvActivate,
      VoidCallback? tvFinish,
    }) => TextField(''')
replace(f, '      readOnly: readOnly,\n      autofocus: autofocus,',
        '      readOnly: readOnly || tvLocked,\n      autofocus: autofocus,\n'
        '      onTap: tvActivate,')
replace(f, '      onSubmitted: onSubmitted,\n      decoration:',
        '''      onSubmitted: tvFinish == null ? onSubmitted : (value) {
        tvFinish();
        onSubmitted?.call(value);
      },
      decoration:''')
replace(f, '            child: CaretOnBoundary(child: fieldFor(node)),',
        '''            child: CaretOnBoundary(
              child: c411FireTvMode
                  ? FireTvTextGate(
                      focusNode: node,
                      enabled: enabled,
                      readOnly: readOnly,
                      builder: (tvNode, locked, activate, finish) => fieldFor(
                        tvNode,
                        tvLocked: locked,
                        tvActivate: activate,
                        tvFinish: finish,
                      ),
                    )
                  : fieldFor(node),
            ),''')

# Settings use a second shared text primitive, with commit-on-blur behavior.
f = 'lib/features/settings/widgets/primitives/settings_text_field.dart'
import_tv(f)
replace(f, "import 'package:c411_app/shared/widgets/fire_tv_mode.dart';\n",
        "import 'package:c411_app/shared/widgets/fire_tv_mode.dart';\n"
        "import 'package:c411_app/shared/widgets/fire_tv_text_gate.dart';\n")
replace(f, '''    final field = AppSelectableExclusion(
      child: CaretOnBoundary(
        child: TextField(
          controller: widget.controller,
          focusNode: _focus,''',
        '''    TextField fieldFor(
      FocusNode node, {
      bool tvLocked = false,
      VoidCallback? tvActivate,
      VoidCallback? tvFinish,
    }) => TextField(
          controller: widget.controller,
          focusNode: node,
          readOnly: tvLocked,
          onTap: tvActivate,''')
replace(f, '''          onSubmitted: widget.onCommit == null && widget.onSubmitted == null
              ? null
              : _onSubmitted,
        ),
      ),
    );''',
        '''          onSubmitted: tvFinish != null
              ? (text) {
                  tvFinish();
                  _onSubmitted(text);
                }
              : widget.onCommit == null && widget.onSubmitted == null
                  ? null
                  : _onSubmitted,
        );
    final field = AppSelectableExclusion(
      child: CaretOnBoundary(
        child: c411FireTvMode
            ? FireTvTextGate(
                focusNode: _focus,
                enabled: true,
                builder: (node, locked, activate, finish) => fieldFor(
                  node,
                  tvLocked: locked,
                  tvActivate: activate,
                  tvFinish: finish,
                ),
              )
            : fieldFor(_focus),
      ),
    );''')

# SelectionArea consumes horizontal caret movement even when a card has focus.
# The upstream code already lets unmodified vertical arrows pass.
f = 'lib/shared/widgets/app_selectable_area.dart'
import_tv(f)
replace(f, '                  ExtendSelectionVerticallyToAdjacentLineIntent:',
        '''                  if (c411FireTvMode)
                    ExtendSelectionByCharacterIntent:
                        _PassCaretMove<ExtendSelectionByCharacterIntent>(),
                  ExtendSelectionVerticallyToAdjacentLineIntent:''')

# Give the catalogue tile an explicit directional shortcut close to its focus.
f = 'lib/features/catalog/widgets/glass/catalog_tile.dart'
import_tv(f)
replace(f, "import 'package:material_ui/material_ui.dart';",
        "import 'package:flutter/services.dart';\n"
        "import 'package:material_ui/material_ui.dart';")
replace(f, '          actions: {\n            ActivateIntent:',
        '''          shortcuts: c411FireTvMode
              ? const {
                  SingleActivator(LogicalKeyboardKey.arrowLeft):
                      DirectionalFocusIntent(TraversalDirection.left),
                  SingleActivator(LogicalKeyboardKey.arrowRight):
                      DirectionalFocusIntent(TraversalDirection.right),
                }
              : const {},
          actions: {
            ActivateIntent:''')

# Upstream desktop-only row policy rejects left/right outright.
f = 'lib/shared/widgets/hoverable_container.dart'
import_tv(f)
replace(f, '        shortcuts: const {\n',
        '''        shortcuts: const {
          if (c411FireTvMode)
            SingleActivator(LogicalKeyboardKey.arrowLeft):
                DirectionalFocusIntent(TraversalDirection.left),
          if (c411FireTvMode)
            SingleActivator(LogicalKeyboardKey.arrowRight):
                DirectionalFocusIntent(TraversalDirection.right),
''')
f = 'lib/shared/widgets/hoverable_container_parts/list_traversal_policy.dart'
replace(f, '      case TraversalDirection.right:\n        return false;',
        '''      case TraversalDirection.right:
        return c411FireTvMode
            ? super.inDirection(currentNode, direction)
            : false;''')

add('test/fire_tv_text_gate_local_test.dart', """import 'package:c411_app/shared/widgets/fire_tv_text_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('remote focus never edits until OK; arrows navigate',
      (tester) async {
    final fieldFocus = FocusNode();
    final nextFocus = FocusNode();
    final controller = TextEditingController();
    addTearDown(fieldFocus.dispose);
    addTearDown(nextFocus.dispose);
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Row(
          children: [
            Expanded(child: FireTvTextGate(
              focusNode: fieldFocus,
              enabled: true,
              builder: (node, locked, activate, finish) => TextField(
                controller: controller,
                focusNode: node,
                readOnly: locked,
                onTap: activate,
                onSubmitted: (_) => finish(),
              ),
            )),
            TextButton(
              focusNode: nextFocus,
              onPressed: () {},
              child: const Text('Next'),
            ),
          ],
        ),
      ),
    ));
    fieldFocus.requestFocus();
    await tester.pump();
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(nextFocus.hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(fieldFocus.hasPrimaryFocus, isTrue);
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse);
    await tester.enterText(find.byType(TextField), 'test');
    expect(controller.text, 'test');
    // Simulate the Android IME opening and then being dismissed with Back.
    tester.view.viewInsets = const FakeViewPadding(bottom: 120);
    await tester.pump();
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
    expect(fieldFocus.hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse);
    nextFocus.requestFocus();
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
    expect(controller.text, 'test');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
""")

# All anchors verified before changing any source. Keep original files once.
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
    print('TV patch already applied.')
PY

[[ "$phase" != patch ]] || exit 0
export CARGO_HOME="$work/cargo"
export RUSTUP_HOME="$work/rustup"
export PUB_CACHE="$work/pub-cache"
export GRADLE_USER_HOME="$work/gradle"
export RUNNER_TEMP="$work/flutter-work"
export JAVA_HOME="$work/android-toolchain/jdk"
export ANDROID_HOME="$work/android-toolchain/sdk"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export ANDROID_NDK_HOME="$ANDROID_HOME/ndk/28.2.13676358"
export PATH="$work/flutter-work/flutter-3.50.4/bin:$CARGO_HOME/bin:$JAVA_HOME/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/build-tools/36.0.0:$PATH"
[[ "$(flutter --version | sed -n '1s/^Flutter \([^ ]*\).*/\1/p')" == 3.50.4 ]] || die 'expected existing Flutter 3.50.4'
[[ -f .dart_tool/package_config.json ]] || die 'existing package configuration missing'
echo 'Testing TV keyboard/focus behavior...'
flutter test --no-pub --dart-define=C411_FIRE_TV=true test/fire_tv_text_gate_local_test.dart
[[ "$phase" != test ]] || exit 0

# No native rebuild. The previous fully verified libraries and local key stay.
old="$work/c411-beta-v0.36.0-firetv-armeabi-v7a.apk"
key="$work/firetv-local.keystore"
[[ -s "$old" && -s "$key" ]] || die 'previous signed APK or private signing key missing'
[[ -s build/crypto-android/jniLibs/armeabi-v7a/libc411_crypto.so ]] || die 'ARM32 crypto output missing'
[[ -s build/link-android/jniLibs/armeabi-v7a/libc411_link_ffi.so ]] || die 'ARM32 link output missing'

echo 'Building the TV UI with the existing ARM32 libraries...'
flutter build apk --no-pub --release --target-platform android-arm \
  --dart-define=C411_CHANNEL=beta --dart-define=C411_BASE_URL=https://c411.org \
  --dart-define=C411_ZIKER_ORIGIN=https://ziker.c411.org --dart-define=C411_FIRE_TV=true
apk="$src/build/app/outputs/flutter-apk/app-release.apk"
[[ -s "$apk" ]] || die 'release APK missing'
python3 - "$apk" "$old" <<'PY'
import sys, zipfile, hashlib
with zipfile.ZipFile(sys.argv[1]) as new, zipfile.ZipFile(sys.argv[2]) as old:
    def libs(z):
        return {n for n in z.namelist() if n.startswith('lib/') and n.endswith('.so')}
    names = libs(new)
    if names != libs(old):
        raise SystemExit('Native library inventory changed unexpectedly')
    if {n.split('/')[1] for n in names} != {'armeabi-v7a'}:
        raise SystemExit('Wrong APK ABI')
    for n in names:
        with new.open(n) as f:
            header = f.read(20)
        if header[:5] != b'\x7fELF\x01' or header[5] != 1 or int.from_bytes(header[18:20], 'little') != 40:
            raise SystemExit('Invalid ARM32 ELF: ' + n)
    for lib in ('libc411_crypto.so', 'libc411_link_ffi.so'):
        n = 'lib/armeabi-v7a/' + lib
        if hashlib.sha256(new.read(n)).digest() != hashlib.sha256(old.read(n)).digest():
            raise SystemExit('Native library changed unexpectedly: ' + lib)
    print(f'Checked {len(names)} ARM32 libraries; crypto and link unchanged.')
PY
umask 077
out="$work/c411-beta-v0.36.0-firetv-nav1-armeabi-v7a.apk"
aligned="$work/c411-firetv-nav1-aligned-unsigned.apk"
zipalign -P 16 -f 4 "$apk" "$aligned"
apksigner sign --ks "$key" --ks-key-alias firetv-local --out "$out" "$aligned"
apksigner verify --verbose "$out"
old_cert="$(apksigner verify --print-certs "$old" | grep 'certificate SHA-256 digest:')"
new_cert="$(apksigner verify --print-certs "$out" | grep 'certificate SHA-256 digest:')"
[[ "$old_cert" == "$new_cert" && -n "$old_cert" ]] || die 'signing certificate differs from previous APK'
sha256sum "$out"
printf '\nLocal signed TV navigation APK: %s\n' "$out"
