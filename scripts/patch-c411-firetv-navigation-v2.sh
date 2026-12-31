#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
# Unofficial C411 Fire TV adaptation; modifications dated 2026-12-31.
# TV navigation v2: make the main shell's rail and header reachable from pages.
# Requires the successful 0.36.0 ARM32 navigation v1 workspace.
set -euo pipefail
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
phase="${1:-build}"
case "$phase" in patch|test|build) ;; *) die 'usage: bash patch-c411-firetv-navigation-v2.sh [patch|test|build]';; esac
work="$HOME/c411-firetv-build-0360"
src="$work/source/c411-app"
v1="$HOME/patch-c411-firetv-navigation.sh"
expected=d38d9643a1ed118228645088c613d7fe593b17aec620dd0a2be9c1e3e44b83f8
[[ -f "$work/source-ready.sha256" && "$(cat "$work/source-ready.sha256")" == "$expected" ]] || die 'wrong source workspace'
[[ -s "$v1" && -s "$work/c411-beta-v0.36.0-firetv-nav1-armeabi-v7a.apk" ]] || die 'navigation v1 build not found'
[[ -f "$src/lib/shared/widgets/fire_tv_text_gate.dart" ]] || die 'navigation v1 source patch not found'
cd "$src"

python3 - "$work" "$v1" <<'PY'
from pathlib import Path
import sys

root = Path.cwd()
work = Path(sys.argv[1])
backups = work / 'firetv-nav2-backups'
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

add('lib/shared/widgets/fire_tv_shell_focus.dart', """import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Keeps normal directional navigation inside a page, then allows crossing
/// nested Navigator/route scopes at their edges to the surrounding TV shell.
/// A root dialog, reader, or full-screen player outside this shell is untouched.
class FireTvShellFocus extends StatefulWidget {
  const FireTvShellFocus({super.key, required this.child});

  final Widget child;

  @override
  State<FireTvShellFocus> createState() => _FireTvShellFocusState();
}

class _FireTvShellFocusState extends State<FireTvShellFocus> {
  final FocusScopeNode _scope = FocusScopeNode(
    debugLabel: 'c411.shell',
    skipTraversal: true,
    directionalTraversalEdgeBehavior: TraversalEdgeBehavior.stop,
  );

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addEarlyKeyEventHandler(_prepareDirection);
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_prepareDirection);
    _scope.dispose();
    super.dispose();
  }

  KeyEventResult _prepareDirection(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey != LogicalKeyboardKey.arrowLeft &&
        event.logicalKey != LogicalKeyboardKey.arrowRight &&
        event.logicalKey != LogicalKeyboardKey.arrowUp &&
        event.logicalKey != LogicalKeyboardKey.arrowDown) {
      return KeyEventResult.ignored;
    }
    if (!_scope.hasFocus) return KeyEventResult.ignored;
    final primary = FocusManager.instance.primaryFocus;
    final focusedContext = primary?.context;
    if (primary == null || focusedContext == null) {
      return KeyEventResult.ignored;
    }
    // Keep popup routes isolated even if a nested Navigator owns one.
    if (ModalRoute.of(focusedContext) is PopupRoute<dynamic>) {
      return KeyEventResult.ignored;
    }
    if (primary == _scope || !primary.ancestors.contains(_scope)) {
      return KeyEventResult.ignored;
    }

    final changed = <FocusScopeNode, TraversalEdgeBehavior>{};
    for (final node in <FocusNode>[primary, ...primary.ancestors]) {
      if (node == _scope) break;
      if (node is FocusScopeNode &&
          node.directionalTraversalEdgeBehavior !=
              TraversalEdgeBehavior.parentScope) {
        changed[node] = node.directionalTraversalEdgeBehavior;
        node.directionalTraversalEdgeBehavior =
            TraversalEdgeBehavior.parentScope;
      }
    }
    // Let the normal shortcut/action (or the v1 text gate) handle the key.
    // Restore route settings immediately afterwards, not on a later navigation.
    if (changed.isNotEmpty) {
      scheduleMicrotask(() {
        for (final entry in changed.entries) {
          if (entry.key.directionalTraversalEdgeBehavior ==
              TraversalEdgeBehavior.parentScope) {
            entry.key.directionalTraversalEdgeBehavior = entry.value;
          }
        }
      });
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => FocusScope.withExternalFocusNode(
    focusScopeNode: _scope,
    autofocus: true,
    child: widget.child,
  );
}
""")

f = 'lib/app/app_shell_parts/shell_frame.dart'
replace(f, "import 'package:flutter/widgets.dart';",
        "import 'package:c411_app/shared/widgets/fire_tv_mode.dart';\n"
        "import 'package:c411_app/shared/widgets/fire_tv_shell_focus.dart';\n"
        "import 'package:flutter/widgets.dart';")
replace(f, """    child: FocusScope(
      autofocus: true,
      skipTraversal: true,
      debugLabel: 'c411.shell',
      child: child,
    ),""",
        """    child: c411FireTvMode
        ? FireTvShellFocus(child: child)
        : FocusScope(
            autofocus: true,
            skipTraversal: true,
            debugLabel: 'c411.shell',
            child: child,
          ),""")

# Offstage does not by itself forbid focus. Hidden branches must not be
# candidates once direction traversal can reach the parent shell.
f = 'lib/app/shell_branch_host.dart'
replace(f, "import 'package:flutter/widgets.dart';",
        "import 'package:c411_app/shared/widgets/fire_tv_mode.dart';\n"
        "import 'package:flutter/widgets.dart';")
replace(f, """        children: [
          for (var i = 0; i < branches.length; i++)
            Offstage(
              offstage: i != activeIndex,
              child: TickerMode(
                enabled: i == activeIndex,
                child: DormantLayout(
                  dormant: i != activeIndex,
                  child: branches[i],
                ),
              ),
            ),
        ],""",
        """        children: [
          for (var i = 0; i < branches.length; i++) _branch(i),
        ],""")
replace(f, """  }
}

/// The `navigatorContainerBuilder`""",
        """  }

  Widget _branch(int i) {
    final body = Offstage(
      offstage: i != activeIndex,
      child: TickerMode(
        enabled: i == activeIndex,
        child: DormantLayout(
          dormant: i != activeIndex,
          child: branches[i],
        ),
      ),
    );
    return c411FireTvMode
        ? ExcludeFocus(excluding: i != activeIndex, child: body)
        : body;
  }
}

/// The `navigatorContainerBuilder`""")

# The breadcrumb's section root is deliberately inert upstream. Give it a
# focusable section-root action on TV, without changing its mobile behavior.
f = 'lib/app/navigation_trail/shell_breadcrumb_bar.dart'
replace(f, "import 'package:flutter/rendering.dart';",
        "import 'package:c411_app/shared/widgets/fire_tv_mode.dart';\n"
        "import 'package:flutter/rendering.dart';")
f = 'lib/app/navigation_trail/shell_breadcrumb_bar_parts/trail_level.dart'
replace(f, """        onTap: segment.popCount == 0
            ? null
            : () => _openLevel(context, segment),""",
        """        onTap: segment.popCount == 0
            ? (c411FireTvMode
                ? () => GoRouter.of(context).go(segment.location)
                : null)
            : () => _openLevel(context, segment),""")

add('test/fire_tv_shell_focus_local_test.dart', """import 'package:c411_app/shared/widgets/fire_tv_shell_focus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('remote crosses between nested page, sidebar and header',
      (tester) async {
    final rail = FocusNode(debugLabel: 'rail');
    final railNext = FocusNode(debugLabel: 'next rail item');
    final header = FocusNode(debugLabel: 'header');
    final first = FocusNode(debugLabel: 'first card');
    final second = FocusNode(debugLabel: 'second card');
    final inner = FocusScopeNode();
    final middle = FocusScopeNode();
    for (final node in [rail, railNext, header, first, second, inner, middle]) {
      addTearDown(node.dispose);
    }
    Widget button(FocusNode node, String label) => SizedBox(
      width: 110,
      height: 50,
      child: TextButton(focusNode: node, onPressed: () {}, child: Text(label)),
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: FireTvShellFocus(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(children: [
                button(rail, 'Home'),
                button(railNext, 'Catalogue'),
              ]),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  button(header, 'Header'),
                  Expanded(child: FocusScope.withExternalFocusNode(
                    focusScopeNode: middle,
                    child: FocusScope.withExternalFocusNode(
                      focusScopeNode: inner,
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: Row(children: [
                          button(first, 'First'),
                          button(second, 'Second'),
                        ]),
                      ),
                    ),
                  )),
                ],
              )),
            ],
          ),
        ),
      ),
    ));
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }
    first.requestFocus();
    await tester.pumpAndSettle();
    await press(LogicalKeyboardKey.arrowRight);
    expect(second.hasPrimaryFocus, isTrue);
    await press(LogicalKeyboardKey.arrowLeft);
    expect(first.hasPrimaryFocus, isTrue);
    await press(LogicalKeyboardKey.arrowLeft);
    expect(railNext.hasPrimaryFocus, isTrue);
    await press(LogicalKeyboardKey.arrowUp);
    expect(rail.hasPrimaryFocus, isTrue);
    await press(LogicalKeyboardKey.arrowDown);
    expect(railNext.hasPrimaryFocus, isTrue);
    await press(LogicalKeyboardKey.arrowRight);
    expect(first.hasPrimaryFocus, isTrue);
    await press(LogicalKeyboardKey.arrowUp);
    expect(header.hasPrimaryFocus, isTrue);
    // Route-specific behavior is restored after the key dispatch.
    expect(inner.directionalTraversalEdgeBehavior, TraversalEdgeBehavior.stop);
    expect(middle.directionalTraversalEdgeBehavior, TraversalEdgeBehavior.stop);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
""")

# Derive a separate build driver from the successful v1 driver. It keeps both
# old APKs and invokes BOTH tests before building the new, signed APK.
driver = Path(sys.argv[2]).read_text()
driver_changes = [
    ('test/fire_tv_text_gate_local_test.dart\n',
     'test/fire_tv_text_gate_local_test.dart test/fire_tv_shell_focus_local_test.dart\n'),
    ('c411-beta-v0.36.0-firetv-nav1-armeabi-v7a.apk',
     'c411-beta-v0.36.0-firetv-nav2-armeabi-v7a.apk'),
    ('c411-firetv-nav1-aligned-unsigned.apk',
     'c411-firetv-nav2-aligned-unsigned.apk'),
]
for old, new in driver_changes:
    if driver.count(old) != 1:
        raise SystemExit(f'Unexpected v1 build driver anchor: {old!r}; no changes written.')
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
    print('TV navigation v2 source patch already applied.')

(work / 'build-firetv-nav2.sh').write_text(driver)
PY

[[ "$phase" != patch ]] || exit 0
bash "$work/build-firetv-nav2.sh" "$phase"
