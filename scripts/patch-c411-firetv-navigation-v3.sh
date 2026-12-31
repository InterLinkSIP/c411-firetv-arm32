#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
# Unofficial C411 Fire TV adaptation; modifications dated 2026-12-31.
# TV navigation v3: viewport fitting, explicit rail/status link, detail actions.
set -euo pipefail
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
phase="${1:-build}"
case "$phase" in patch|test|build) ;; *) die 'usage: bash patch-c411-firetv-navigation-v3.sh [patch|test|build]';; esac
work="$HOME/c411-firetv-build-0360"
src="$work/source/c411-app"
expected=d38d9643a1ed118228645088c613d7fe593b17aec620dd0a2be9c1e3e44b83f8
[[ -f "$work/source-ready.sha256" && "$(cat "$work/source-ready.sha256")" == "$expected" ]] || die 'wrong source workspace'
[[ -s "$work/build-firetv-nav2.sh" && -f "$src/lib/shared/widgets/fire_tv_shell_focus.dart" ]] || die 'navigation v2 patch not found'
cd "$src"

python3 - "$work" <<'PY'
from pathlib import Path
import sys

root = Path.cwd()
work = Path(sys.argv[1])
backups = work / 'firetv-nav3-backups'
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

def import_before(file, anchor, name):
    p = root / file
    line = "import 'package:c411_app/shared/widgets/" + name + ".dart';\n"
    if line not in changes.get(p, p.read_text()):
        replace(file, anchor, line + anchor)

add('lib/shared/widgets/fire_tv_card_visibility.dart', """import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Keep a complete card in the actual vertical scroll viewport, not merely
/// the focused descendant or the trailing edge of the card.
void keepFireTvCardVisible(BuildContext context) {
  final scroller = Scrollable.maybeOf(context);
  if (scroller == null) return;
  final position = scroller.position;
  if (position.axis != Axis.vertical ||
      !position.hasPixels || !position.hasContentDimensions) return;
  final render = context.findRenderObject();
  if (render == null || !render.attached) return;
  final viewport = RenderAbstractViewport.maybeOf(render);
  if (viewport == null) return;
  final start = viewport.getOffsetToReveal(render, 0).offset;
  final end = viewport.getOffsetToReveal(render, 1).offset;
  if (!start.isFinite || !end.isFinite) return;
  final pixels = position.pixels;
  // If the card cannot fit at all, prefer to reveal its artwork at the top.
  final target = (end > start
      ? start
      : pixels.clamp(end, start).toDouble())
      .clamp(position.minScrollExtent, position.maxScrollExtent)
      .toDouble();
  if ((target - pixels).abs() > 0.5) position.jumpTo(target);
}

/// Reduce only oversized posters for the TV's available catalogue height.
double fireTvPosterWidth({
  required double preferredWidth,
  required double viewportHeight,
  required double textHeight,
  required double gap,
  required double aspect,
}) {
  if (!viewportHeight.isFinite || viewportHeight <= 0) return preferredWidth;
  final fit = (viewportHeight - textHeight - gap - 8) * aspect;
  return math.min(preferredWidth, math.max(64.0, fit));
}
""")

f = 'lib/features/catalog/widgets/glass/catalog_tile.dart'
import_before(f, "import 'package:c411_app/shared/widgets/room_accent.dart';", 'fire_tv_card_visibility')
replace(f, '  bool _focused = false;\n', '''  bool _focused = false;
  bool _tvHasFocus = false;

  void _onTvFocus(bool focused) {
    _tvHasFocus = focused;
    if (!focused) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _tvHasFocus) keepFireTvCardVisible(context);
    });
  }
''')
replace(f, '          onShowHoverHighlight: (value) => setState(() => _hovered = value),',
        '''          onFocusChange: c411FireTvMode ? _onTvFocus : null,
          onShowHoverHighlight: (value) => setState(() => _hovered = value),''')

f = 'lib/features/catalog/widgets/video_cards/video_listing.dart'
import_before(f, "import 'package:flutter/rendering.dart';", 'fire_tv_card_visibility')
import_before(f, "import 'package:flutter/rendering.dart';", 'fire_tv_mode')
replace(f, '    final count = math.max(1, (width / (posterExtent + _columnGap)).ceil());',
        '''    final maxPoster = c411FireTvMode
        ? fireTvPosterWidth(
            preferredWidth: posterExtent,
            viewportHeight: constraints.viewportMainAxisExtent,
            textHeight: infoHeight,
            gap: AppSpacing.sm,
            aspect: kVideoPosterAspect,
          )
        : posterExtent;
    final count = math.max(1, ((width +
        (maxPoster < posterExtent ? _columnGap : 0)) /
        (maxPoster + _columnGap)).ceil());''')

# The custom ARM32 build cannot install the official update. Preserve all
# other warning banners while freeing the space occupied by this invitation.
f = 'lib/app/app_shell_parts/shell_banners.dart'
import_before(f, "import 'package:flutter/widgets.dart';", 'fire_tv_mode')
replace(f, '          const UpdateBanner(),', '          if (!c411FireTvMode) const UpdateBanner(),')

add('lib/shared/widgets/fire_tv_chrome_focus.dart', """import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// A deliberate, short route to the machine switcher from the rail foot.
/// It does not intercept Down in the catalogue or in settings pages.
class FireTvChromeFocus extends StatefulWidget {
  const FireTvChromeFocus({super.key, required this.child});
  final Widget child;

  @override
  State<FireTvChromeFocus> createState() => _FireTvChromeFocusState();
}

class _FireTvChromeFocusState extends State<FireTvChromeFocus> {
  final settings = FocusNode(debugLabel: 'TV settings door');
  final engine = FocusNode(debugLabel: 'TV machine door');

  @override
  void dispose() {
    settings.dispose();
    engine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _ChromeNodes(
    settings: settings,
    engine: engine,
    child: widget.child,
  );
}

class _ChromeNodes extends InheritedWidget {
  const _ChromeNodes({
    required this.settings, required this.engine, required super.child,
  });
  final FocusNode settings;
  final FocusNode engine;
  @override
  bool updateShouldNotify(_ChromeNodes oldWidget) =>
      settings != oldWidget.settings || engine != oldWidget.engine;
}

class FireTvChromeDoor extends StatelessWidget {
  const FireTvChromeDoor({
    super.key, required this.settings, required this.builder,
  });
  final bool settings;
  final Widget Function(FocusNode?) builder;

  @override
  Widget build(BuildContext context) {
    final nodes = context.dependOnInheritedWidgetOfExactType<_ChromeNodes>();
    if (nodes == null) return builder(null);
    final source = settings ? nodes.settings : nodes.engine;
    final target = settings ? nodes.engine : nodes.settings;
    final key = settings
        ? LogicalKeyboardKey.arrowDown : LogicalKeyboardKey.arrowUp;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (_, event) {
        if ((event is KeyDownEvent || event is KeyRepeatEvent) &&
            event.logicalKey == key && source.hasPrimaryFocus &&
            target.context != null && target.canRequestFocus) {
          target.requestFocus();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: builder(source),
    );
  }
}
""")

f = 'lib/app/app_shell_parts/shell_frame.dart'
import_before(f, "import 'package:flutter/widgets.dart';", 'fire_tv_chrome_focus')
replace(f, '        ? FireTvShellFocus(child: child)',
        '        ? FireTvShellFocus(child: FireTvChromeFocus(child: child))')

f = 'lib/app/sidebar_parts/sidebar_item.dart'
replace(f, '    this.leading,\n    super.key,', '    this.leading,\n    this.focusNode,\n    super.key,')
replace(f, '  final Widget? leading;', '  final Widget? leading;\n  final FocusNode? focusNode;')
replace(f, '          focusable: true,\n          semanticLabel: name,',
        '          focusable: true,\n          focusNode: widget.focusNode,\n          semanticLabel: name,')

f = 'lib/app/sidebar.dart'
import_before(f, "import 'package:flutter_riverpod/flutter_riverpod.dart';", 'fire_tv_chrome_focus')
replace(f, '''          SidebarSel.settings,
          child: SidebarItem(
            icon: AppSymbols.settings,
            label: t.app.sidebar.railSettings,
            title: t.app.sidebar.settings,
            paintsActive: true,
            activeKey: SidebarSel.settingsIndicator.key,
            isActive: lit && currentIndex == 2,
            onTap: () => onDestinationSelected(2),
          ),''',
        '''          SidebarSel.settings,
          child: FireTvChromeDoor(
            settings: true,
            builder: (node) => SidebarItem(
              focusNode: node,
              icon: AppSymbols.settings,
              label: t.app.sidebar.railSettings,
              title: t.app.sidebar.settings,
              paintsActive: true,
              activeKey: SidebarSel.settingsIndicator.key,
              isActive: lit && currentIndex == 2,
              onTap: () => onDestinationSelected(2),
            ),
          ),''')

f = 'lib/app/status_bar_parts/status_bar_item.dart'
replace(f, '    this.semanticLabel,\n    super.key,', '    this.semanticLabel,\n    this.focusNode,\n    super.key,')
replace(f, '  final String? semanticLabel;', '  final String? semanticLabel;\n  final FocusNode? focusNode;')
replace(f, '        focusable: true,\n        semanticLabel: semanticLabel,',
        '        focusable: true,\n        focusNode: focusNode,\n        semanticLabel: semanticLabel,')

f = 'lib/app/status_bar_parts/engine_statement.dart'
import_before(f, "import 'package:flutter_riverpod/flutter_riverpod.dart';", 'fire_tv_chrome_focus')
replace(f, '''            child: StatusBarItem(
              icon: icon,''',
        '''            child: FireTvChromeDoor(
              settings: false,
              builder: (node) => StatusBarItem(
              focusNode: node,
              icon: icon,''')
replace(f, '''                RoutePaths.settingsPage(machineSettingsPage(locality)),
              ),
            ),
          ),''',
        '''                RoutePaths.settingsPage(machineSettingsPage(locality)),
              ),
              ),
            ),
          ),''')

add('lib/shared/widgets/fire_tv_action_row.dart', """import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Prefer the enabled action in the same visual row before leaving the row.
/// Up/down, popups and actions outside the group retain ordinary behavior.
class FireTvActionRow extends StatelessWidget {
  const FireTvActionRow({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onKeyEvent: (group, event) {
      if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
        return KeyEventResult.ignored;
      }
      final right = event.logicalKey == LogicalKeyboardKey.arrowRight;
      if (!right && event.logicalKey != LogicalKeyboardKey.arrowLeft) {
        return KeyEventResult.ignored;
      }
      final current = FocusManager.instance.primaryFocus;
      if (current == null || !current.ancestors.contains(group)) {
        return KeyEventResult.ignored;
      }
      final origin = current.rect;
      FocusNode? best;
      double distance = double.infinity;
      for (final node in group.traversalDescendants) {
        if (node == current || node.context == null || !node.canRequestFocus) continue;
        final rect = node.rect;
        if (rect.bottom <= origin.top || rect.top >= origin.bottom) continue;
        final dx = (rect.center.dx - origin.center.dx) * (right ? 1 : -1);
        if (dx > 0 && dx < distance) {
          best = node;
          distance = dx;
        }
      }
      if (best == null) return KeyEventResult.ignored;
      FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
        best, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
      return KeyEventResult.handled;
    },
    child: child,
  );
}

/// Material button hover/overlay colors do not reliably distinguish remote
/// focus. Draw a layout-neutral, high-contrast ring for the actual focus.
class FireTvFocusOutline extends StatefulWidget {
  const FireTvFocusOutline({super.key, required this.child});
  final Widget child;

  @override
  State<FireTvFocusOutline> createState() => _FireTvFocusOutlineState();
}

class _FireTvFocusOutlineState extends State<FireTvFocusOutline> {
  bool _focused = false;
  @override
  Widget build(BuildContext context) => Focus(
    skipTraversal: true,
    canRequestFocus: false,
    onFocusChange: (value) {
      if (mounted && _focused != value) setState(() => _focused = value);
    },
    child: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(9),
        border: _focused ? Border.all(color: Colors.white, width: 2) : null,
      ),
      child: widget.child,
    ),
  );
}
""")

f = 'lib/shared/widgets/buttons/src/button_shell.dart'
import_before(f, "import 'package:material_ui/material_ui.dart';", 'fire_tv_action_row')
import_before(f, "import 'package:material_ui/material_ui.dart';", 'fire_tv_mode')
replace(f, '        child: TouchTarget(child: tipped),',
        '''        child: TouchTarget(
          child: c411FireTvMode ? FireTvFocusOutline(child: tipped) : tipped,
        ),''')

f = 'lib/shared/widgets/buttons/app_button.dart'
replace(f, '    this.semanticLabel,\n  })', '    this.semanticLabel,\n    this.autofocus = false,\n  })')
replace(f, '  final String? semanticLabel;', '  final String? semanticLabel;\n  final bool autofocus;')
replace(f, '    final elevated = ElevatedButton(\n      onPressed:',
        '    final elevated = ElevatedButton(\n      autofocus: autofocus,\n      onPressed:')

f = 'lib/features/catalog/widgets/video_detail/hero_version_doors.dart'
import_before(f, "import 'package:flutter_riverpod/flutter_riverpod.dart';", 'fire_tv_action_row')
import_before(f, "import 'package:flutter_riverpod/flutter_riverpod.dart';", 'fire_tv_mode')
replace(f, '        selector: CatalogVideoDetailSel.videoDetailPlay,',
        '        selector: CatalogVideoDetailSel.videoDetailPlay,\n        autofocus: c411FireTvMode && !streaming,')
replace(f, '''                child: Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: doors,
                ),''',
        '''                child: _actionWrap(doors),''')
replace(f, '''    );
  }
}
''', '''    );
  }

  Widget _actionWrap(List<Widget> doors) {
    final row = Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: doors,
    );
    return c411FireTvMode ? FireTvActionRow(child: row) : row;
  }
}
''')

add('test/fire_tv_navigation_v3_local_test.dart', """import 'package:c411_app/shared/widgets/fire_tv_action_row.dart';
import 'package:c411_app/shared/widgets/fire_tv_card_visibility.dart';
import 'package:c411_app/shared/widgets/fire_tv_chrome_focus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('TV poster width fits a short viewport without changing larger ones', () {
    double width(double height) => fireTvPosterWidth(
      preferredWidth: 180, viewportHeight: height, textHeight: 60,
      gap: 8, aspect: 2 / 3,
    );
    expect(width(500), 180);
    expect(width(220), closeTo(96, 0.001));
  });

  testWidgets('reveal the whole card when returning above the viewport',
      (tester) async {
    final controller = ScrollController();
    final card = GlobalKey();
    final viewport = GlobalKey();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Center(child: SizedBox(
        key: viewport, width: 300, height: 200,
        child: ListView(
          controller: controller, padding: EdgeInsets.zero,
          children: [
            SizedBox(key: card, height: 120),
            const SizedBox(height: 120),
            const SizedBox(height: 120),
            const SizedBox(height: 120),
          ],
        ),
      )),
    ));
    controller.jumpTo(70);
    await tester.pump();
    expect(tester.getTopLeft(find.byKey(card)).dy,
        lessThan(tester.getTopLeft(find.byKey(viewport)).dy));
    keepFireTvCardVisible(card.currentContext!);
    await tester.pumpAndSettle();
    expect(controller.offset, closeTo(0, 0.01));
    expect(tester.getTopLeft(find.byKey(card)).dy,
        greaterThanOrEqualTo(tester.getTopLeft(find.byKey(viewport)).dy));
    expect(tester.getBottomLeft(find.byKey(card)).dy,
        lessThanOrEqualTo(tester.getBottomLeft(find.byKey(viewport)).dy));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Down from Settings reaches the machine; OK acts; Up returns',
      (tester) async {
    FocusNode? settings, machine;
    var activated = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: FireTvChromeFocus(
      child: Column(children: [
        FireTvChromeDoor(settings: true, builder: (node) {
          settings = node;
          return TextButton(focusNode: node, onPressed: () {},
              child: const Text('Settings'));
        }),
        const Spacer(),
        FireTvChromeDoor(settings: false, builder: (node) {
          machine = node;
          return TextButton(focusNode: node, onPressed: () => activated++,
              child: const Text('Machine'));
        }),
      ]),
    ))));
    settings!.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(machine!.hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(activated, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(settings!.hasPrimaryFocus, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('right and left remain on the primary detail action row',
      (tester) async {
    final play = FocusNode(), download = FocusNode(), quality = FocusNode();
    for (final node in [play, download, quality]) addTearDown(node.dispose);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FireTvActionRow(child: Row(children: [
          TextButton(focusNode: play, onPressed: () {}, child: const Text('Play')),
          TextButton(focusNode: download, onPressed: () {}, child: const Text('Download')),
        ])),
        TextButton(focusNode: quality, onPressed: () {}, child: const Text('Quality')),
      ],
    ))));
    play.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(download.hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(play.hasPrimaryFocus, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
""")

driver = (work / 'build-firetv-nav2.sh').read_text()
driver_changes = [
    ('test/fire_tv_text_gate_local_test.dart test/fire_tv_shell_focus_local_test.dart\n',
     'test/fire_tv_text_gate_local_test.dart test/fire_tv_shell_focus_local_test.dart test/fire_tv_navigation_v3_local_test.dart\n'),
    ('c411-beta-v0.36.0-firetv-nav2-armeabi-v7a.apk',
     'c411-beta-v0.36.0-firetv-nav3-armeabi-v7a.apk'),
    ('c411-firetv-nav2-aligned-unsigned.apk',
     'c411-firetv-nav3-aligned-unsigned.apk'),
]
for old, new in driver_changes:
    if driver.count(old) != 1:
        raise SystemExit(f'Unexpected v2 build driver anchor: {old!r}; no changes written.')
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
    print('TV navigation v3 source patch already applied.')
(work / 'build-firetv-nav3.sh').write_text(driver)
PY

[[ "$phase" != patch ]] || exit 0
bash "$work/build-firetv-nav3.sh" "$phase"
