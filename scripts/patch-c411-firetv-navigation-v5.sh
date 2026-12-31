#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
# Unofficial C411 Fire TV adaptation; modifications dated 2026-12-31.
# TV navigation v5: segments, hover doors, top bar, grid escape and video tools.
set -euo pipefail
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
phase="${1:-build}"
case "$phase" in patch|test|build) ;; *) die 'usage: bash patch-c411-firetv-navigation-v5.sh [patch|test|build]';; esac
work="$HOME/c411-firetv-build-0360"
src="$work/source/c411-app"
expected=d38d9643a1ed118228645088c613d7fe593b17aec620dd0a2be9c1e3e44b83f8
[[ -f "$work/source-ready.sha256" && "$(cat "$work/source-ready.sha256")" == "$expected" ]] || die 'wrong source workspace'
[[ -s "$work/build-firetv-nav4.sh" && -s "$work/c411-beta-v0.36.0-firetv-nav4-armeabi-v7a.apk" ]] || die 'verified navigation v4 build not found'
cd "$src"

python3 - "$work" <<'PY'
from pathlib import Path
import sys

root = Path.cwd()
work = Path(sys.argv[1])
backups = work / 'firetv-nav5-backups'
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

def imports(file, anchor, *names):
    for name in names:
        line = "import 'package:c411_app/shared/widgets/" + name + ".dart';\n"
        p = root / file
        if line not in changes.get(p, p.read_text()):
            replace(file, anchor, line + anchor)

add('lib/shared/widgets/fire_tv_remote_target.dart', """import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'fire_tv_mode.dart';

bool fireTvOk(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.select ||
    key == LogicalKeyboardKey.enter ||
    key == LogicalKeyboardKey.numpadEnter ||
    key == LogicalKeyboardKey.space;

/// Adds a real remote focus stop to a mouse-only control, without changing
/// the pointer callbacks, layout, or desktop rendering.
class FireTvRemoteTarget extends StatefulWidget {
  const FireTvRemoteTarget({
    super.key,
    required this.child,
    required this.onActivate,
    this.autofocus = false,
    this.focusNode,
  });

  final Widget child;
  final VoidCallback? onActivate;
  final bool autofocus;
  final FocusNode? focusNode;

  @override
  State<FireTvRemoteTarget> createState() => _FireTvRemoteTargetState();
}

class _FireTvRemoteTargetState extends State<FireTvRemoteTarget> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    if (!c411FireTvMode) return widget.child;
    return Focus(
      focusNode: widget.focusNode,
      canRequestFocus: widget.onActivate != null,
      skipTraversal: widget.onActivate == null,
      autofocus: widget.autofocus && widget.onActivate != null,
      onFocusChange: (value) {
        if (mounted && _focused != value) setState(() => _focused = value);
      },
      onKeyEvent: (node, event) {
        if (!node.hasPrimaryFocus || widget.onActivate == null ||
            !fireTvOk(event.logicalKey)) return KeyEventResult.ignored;
        if (event is KeyDownEvent) widget.onActivate!();
        return KeyEventResult.handled;
      },
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: _focused ? Border.all(color: Colors.white, width: 2) : null,
        ),
        child: widget.child,
      ),
    );
  }
}
""")

add('lib/shared/widgets/fire_tv_navigation_regions.dart', """import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'fire_tv_mode.dart';
import 'fire_tv_remote_target.dart';

Rect? fireTvFocusRect(FocusNode node) {
  final box = node.context?.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  final rect = node.rect;
  return rect.isFinite && !rect.isEmpty ? rect : null;
}

bool _editing(FocusNode node) {
  var editing = false;
  node.context?.visitAncestorElements((element) {
    final widget = element.widget;
    if (widget is EditableText && !widget.readOnly) {
      editing = true;
      return false;
    }
    return true;
  });
  return editing;
}

bool _isDirection(KeyEvent event) =>
    event is KeyDownEvent || event is KeyRepeatEvent;

bool _popup(FocusNode node) {
  final context = node.context;
  return context == null || ModalRoute.of(context) is PopupRoute<dynamic>;
}

void _focus(FocusNode node) {
  FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
    node, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
  );
}

/// Top-bar movement is positional and bypasses the resting search field's
/// internal directional policy. Editing itself remains entirely untouched.
class FireTvHorizontalRegion extends StatefulWidget {
  const FireTvHorizontalRegion({super.key, required this.child});
  final Widget child;
  @override
  State<FireTvHorizontalRegion> createState() => _FireTvHorizontalRegionState();
}

class _FireTvHorizontalRegionState extends State<FireTvHorizontalRegion> {
  final _region = FocusNode(debugLabel: 'TV horizontal region');
  @override
  void initState() {
    super.initState();
    if (c411FireTvMode) FocusManager.instance.addEarlyKeyEventHandler(_key);
  }
  @override
  void dispose() {
    if (c411FireTvMode) FocusManager.instance.removeEarlyKeyEventHandler(_key);
    _region.dispose();
    super.dispose();
  }
  KeyEventResult _key(KeyEvent event) {
    if (!_isDirection(event) || !_region.hasFocus) return KeyEventResult.ignored;
    final right = event.logicalKey == LogicalKeyboardKey.arrowRight;
    if (!right && event.logicalKey != LogicalKeyboardKey.arrowLeft) {
      return KeyEventResult.ignored;
    }
    final current = FocusManager.instance.primaryFocus;
    if (current == null || _popup(current) || _editing(current)) {
      return KeyEventResult.ignored;
    }
    final origin = fireTvFocusRect(current);
    if (origin == null) return KeyEventResult.ignored;
    FocusNode? best;
    double distance = double.infinity;
    for (final node in _region.traversalDescendants) {
      if (node == current || node is FocusScopeNode) continue;
      final rect = fireTvFocusRect(node);
      if (rect == null || rect.top >= origin.bottom || rect.bottom <= origin.top) {
        continue;
      }
      final dx = (rect.center.dx - origin.center.dx) * (right ? 1 : -1);
      if (dx > 0 && dx < distance) {
        best = node;
        distance = dx;
      }
    }
    if (best == null) return KeyEventResult.ignored;
    _focus(best);
    return KeyEventResult.handled;
  }
  @override
  Widget build(BuildContext context) => !c411FireTvMode ? widget.child : Focus(
    focusNode: _region, canRequestFocus: false, skipTraversal: true,
    child: widget.child,
  );
}

/// A row-focused desktop grid consumes its own arrows. Give the remote a
/// guaranteed left exit, and up/down exits at the first/last rows, before
/// the grid consumes those events. Normal row movement remains PlutoGrid's.
class FireTvGridExit extends StatefulWidget {
  const FireTvGridExit({
    super.key, required this.child, required this.rowIndex,
    required this.rowCount, required this.activateRow,
  });
  final Widget child;
  final int? Function() rowIndex;
  final int Function() rowCount;
  final bool Function() activateRow;
  @override
  State<FireTvGridExit> createState() => _FireTvGridExitState();
}

class _FireTvGridExitState extends State<FireTvGridExit> {
  final _grid = FocusNode(debugLabel: 'TV transfers grid');
  @override
  void initState() {
    super.initState();
    if (c411FireTvMode) FocusManager.instance.addEarlyKeyEventHandler(_key);
  }
  @override
  void dispose() {
    if (c411FireTvMode) FocusManager.instance.removeEarlyKeyEventHandler(_key);
    _grid.dispose();
    super.dispose();
  }
  KeyEventResult _key(KeyEvent event) {
    if (!_isDirection(event) || !_grid.hasFocus) return KeyEventResult.ignored;
    final current = FocusManager.instance.primaryFocus;
    if (current == null || _popup(current) || _editing(current)) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (fireTvOk(key)) {
      if (event is KeyRepeatEvent) return KeyEventResult.handled;
      if (widget.activateRow()) return KeyEventResult.handled;
      return KeyEventResult.ignored;
    }
    final index = widget.rowIndex();
    final count = widget.rowCount();
    final left = key == LogicalKeyboardKey.arrowLeft;
    final up = key == LogicalKeyboardKey.arrowUp && (index == null || index <= 0);
    final down = key == LogicalKeyboardKey.arrowDown &&
        (count == 0 || (index != null && index >= count - 1));
    if (!left && !up && !down) return KeyEventResult.ignored;
    final shell = _grid.ancestors.whereType<FocusScopeNode>()
        .where((node) => node.debugLabel == 'c411.shell').firstOrNull;
    final area = fireTvFocusRect(_grid);
    if (shell == null || area == null) return KeyEventResult.ignored;
    FocusNode? best;
    double distance = double.infinity;
    // A row's y position may be represented by the grid's entire focus box.
    // Aim at the header or sidebar, not a random offscreen table column.
    for (final node in shell.traversalDescendants) {
      if (node is FocusScopeNode || node == _grid ||
          node.ancestors.contains(_grid)) continue;
      final rect = fireTvFocusRect(node);
      if (rect == null) continue;
      final center = rect.center;
      final double score;
      if (left) {
        if (center.dx >= area.left) continue;
        score = (area.left - center.dx) * 2 + (center.dy - area.top).abs();
      } else {
        if (center.dx < area.left || center.dx > area.right) continue;
        if (up && center.dy >= area.top) continue;
        if (down && center.dy <= area.bottom) continue;
        score = (center.dy - (up ? area.top : area.bottom)).abs() * 2 +
            (center.dx - area.left).abs() * 0.25;
      }
      if (score < distance) {
        best = node;
        distance = score;
      }
    }
    if (best == null) return KeyEventResult.ignored;
    _focus(best);
    return KeyEventResult.handled;
  }
  @override
  Widget build(BuildContext context) => !c411FireTvMode ? widget.child : Focus(
    focusNode: _grid, canRequestFocus: false, skipTraversal: true,
    child: widget.child,
  );
}
""")

# Both appearances of the segmented filter used in Home and other sections.
f = 'lib/shared/widgets/app_segmented_control.dart'
imports(f, "import 'package:material_ui/material_ui.dart';", 'fire_tv_remote_target')
f = 'lib/shared/widgets/app_segmented_control_parts/segment.dart'
replace(f, '    return tip == null ? body : Tooltip(message: tip, child: body);',
        '''    return FireTvRemoteTarget(
      onActivate: enabled ? onTap : null,
      child: tip == null ? body : Tooltip(message: tip, child: body),
    );''')
f = 'lib/shared/widgets/app_segmented_control_parts/glass_segment.dart'
imports(f, "import 'package:material_ui/material_ui.dart';", 'fire_tv_remote_target')
replace(f, '    return tip == null ? body : Tooltip(message: tip, child: body);',
        '''    return FireTvRemoteTarget(
      onActivate: enabled ? widget.onTap : null,
      child: tip == null ? body : Tooltip(message: tip, child: body),
    );''')

# Community, balance, rewards and other hover doors. Actual DPAD_CENTER
# is LogicalKeyboardKey.select, not the Enter event of a desktop keyboard.
f = 'lib/shared/widgets/hover_menu.dart'
imports(f, "import 'package:material_ui/material_ui.dart';", 'fire_tv_mode')
replace(f, '        event.logicalKey == LogicalKeyboardKey.numpadEnter;',
        '''        event.logicalKey == LogicalKeyboardKey.numpadEnter ||
        (c411FireTvMode && event.logicalKey == LogicalKeyboardKey.select);''')
replace(f, '''                      FocusManager.instance.highlightMode ==
                          FocusHighlightMode.traditional;''',
        '''                      (c411FireTvMode ||
                          FocusManager.instance.highlightMode ==
                              FocusHighlightMode.traditional);''')

# Tabs may still change selection with arrows, but must release the remote
# at either end instead of wrapping forever inside the tab strip.
f = 'lib/shared/widgets/dashboard/app_dashboard_head.dart'
imports(f, "import 'package:material_ui/material_ui.dart';", 'fire_tv_mode')
replace(f, '''    if (target == null) return KeyEventResult.ignored;
    final id = items[target].id;''',
        '''    if (target == null) return KeyEventResult.ignored;
    if (c411FireTvMode) {
      final rtl = Directionality.of(context) == TextDirection.rtl;
      final key = event.logicalKey;
      final backward = rtl ? LogicalKeyboardKey.arrowRight : LogicalKeyboardKey.arrowLeft;
      final forward = rtl ? LogicalKeyboardKey.arrowLeft : LogicalKeyboardKey.arrowRight;
      if ((index == 0 && key == backward) ||
          (index == items.length - 1 && key == forward)) {
        return KeyEventResult.ignored;
      }
    }
    final id = items[target].id;''')

f = 'lib/app/top_bar/shell_top_bar.dart'
imports(f, "import 'package:flutter/widgets.dart';", 'fire_tv_navigation_regions')
replace(f, '                      child: CustomMultiChildLayout(',
        '                      child: FireTvHorizontalRegion(child: CustomMultiChildLayout(')
replace(f, '''                        ],
                      ),
                    ),
                  ],''',
        '''                        ],
                      )),
                    ),
                  ],''')

f = 'lib/features/torrent/widgets/torrent_table.dart'
imports(f, "import 'package:material_ui/material_ui.dart';", 'fire_tv_navigation_regions')
replace(f, '''      TorrentSel.torrentTable,
      child: Listener(''',
        '''      TorrentSel.torrentTable,
      child: FireTvGridExit(
        rowIndex: () => _stateManager?.currentRowIdx,
        rowCount: () => _stateManager?.refRows.length ?? 0,
        activateRow: () {
          final row = _stateManager?.currentRow;
          final id = row?.cells[TorrentColumnFields.id]?.value as int?;
          if (id == null) return false;
          ref.read(torrentPanelSelectionProvider.notifier).toggle((
            scope: scope, id: id,
          ));
          return true;
        },
        child: Listener(''')
replace(f, '''          grid: () => _cachedGrid!,
        ),
      ),
    );''',
        '''          grid: () => _cachedGrid!,
        ),
        ),
      ),
    );''')

add('lib/features/media/widgets/fire_tv_player_menu.dart', """import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:c411_app/shared/widgets/fire_tv_mode.dart';
import 'package:c411_app/shared/widgets/fire_tv_navigation_regions.dart';
import 'package:c411_app/shared/widgets/fire_tv_remote_target.dart';

/// Two explicit modes. Normal mode retains OK play/pause and Left/Right seek;
/// Down opens the bottom tools, where Left/Right select and OK activates.
class FireTvPlayerMenuController extends ValueNotifier<bool> {
  FireTvPlayerMenuController() : super(false);
  final tools = FocusScopeNode(debugLabel: 'TV video tools', skipTraversal: true);
  bool _disposed = false;
  bool get available => tools.context != null;

  List<FocusNode> get _buttons {
    final nodes = tools.traversalDescendants.where((node) =>
      node.debugLabel == 'TV video button' && fireTvFocusRect(node) != null
    ).toList();
    nodes.sort((a, b) {
      final x = fireTvFocusRect(a)!.center.dx.compareTo(
        fireTvFocusRect(b)!.center.dx,
      );
      return x != 0 ? x : fireTvFocusRect(a)!.center.dy.compareTo(
        fireTvFocusRect(b)!.center.dy,
      );
    });
    return nodes;
  }

  void open() {
    if (!available || value) return;
    value = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed || !value || !available) return;
      final nodes = _buttons;
      if (nodes.isNotEmpty) nodes.first.requestFocus();
    });
  }

  void close() {
    if (!value) return;
    value = false;
    if (available && tools.hasFocus) tools.unfocus();
  }

  bool handle(KeyEvent event) {
    if (!available || event is KeyUpEvent) return false;
    final key = event.logicalKey;
    if (!value) {
      if (key == LogicalKeyboardKey.arrowDown) {
        if (event is KeyDownEvent) open();
        return true;
      }
      return false;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      if (event is KeyDownEvent) close();
      return true;
    }
    if (key == LogicalKeyboardKey.arrowDown) return true;
    if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.arrowRight) {
      final nodes = _buttons;
      if (nodes.isEmpty) return true;
      final index = nodes.indexOf(FocusManager.instance.primaryFocus ?? tools);
      final next = index < 0 ? 0 :
          (index + (key == LogicalKeyboardKey.arrowRight ? 1 : -1))
              .clamp(0, nodes.length - 1).toInt();
      nodes[next].requestFocus();
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    _disposed = true;
    tools.dispose();
    super.dispose();
  }
}

class FireTvPlayerMenuScope extends InheritedWidget {
  const FireTvPlayerMenuScope({super.key, required this.controller, required super.child});
  final FireTvPlayerMenuController controller;
  static FireTvPlayerMenuController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FireTvPlayerMenuScope>()?.controller;
  @override
  bool updateShouldNotify(FireTvPlayerMenuScope oldWidget) =>
      controller != oldWidget.controller;
}

/// Only the real bottom tool row, not the hidden touch gestures, may acquire
/// remote focus. The controller's scope stays mounted even when the row hides.
class FireTvPlayerTools extends StatelessWidget {
  const FireTvPlayerTools({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final menu = FireTvPlayerMenuScope.maybeOf(context);
    if (!c411FireTvMode || menu == null) return child;
    return ValueListenableBuilder<bool>(
      valueListenable: menu,
      builder: (context, open, child) => FocusScope.withExternalFocusNode(
        focusScopeNode: menu.tools,
        child: ExcludeFocus(excluding: !open, child: child!),
      ),
      child: child,
    );
  }
}

class FireTvPlayerButton extends StatefulWidget {
  const FireTvPlayerButton({
    super.key, required this.child, required this.onActivate,
  });
  final Widget child;
  final VoidCallback? onActivate;
  @override
  State<FireTvPlayerButton> createState() => _FireTvPlayerButtonState();
}

class _FireTvPlayerButtonState extends State<FireTvPlayerButton> {
  final node = FocusNode(debugLabel: 'TV video button');
  @override
  void dispose() {
    node.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    if (!c411FireTvMode ||
        context.findAncestorWidgetOfExactType<FireTvPlayerTools>() == null) {
      return widget.child;
    }
    return FireTvRemoteTarget(
      focusNode: node, onActivate: widget.onActivate, child: widget.child,
    );
  }
}
""")

f = 'lib/features/media/widgets/video_keyboard_scope.dart'
replace(f, "import 'package:c411_app/features/media/widgets/video_controls_overlay.dart'",
        "import 'package:c411_app/features/media/widgets/fire_tv_player_menu.dart';\n"
        "import 'package:c411_app/features/media/widgets/video_controls_overlay.dart'")
replace(f, "import 'package:c411_app/shared/widgets/fire_tv_mode.dart';",
        "import 'package:c411_app/shared/widgets/fire_tv_mode.dart';\n"
        "import 'package:c411_app/shared/widgets/fire_tv_remote_target.dart';")
replace(f, '  VideoSession? _boundSession;',
        '  final _tvMenu = FireTvPlayerMenuController();\n\n  VideoSession? _boundSession;')
replace(f, '    _sync.dispose();\n    super.dispose();',
        '    _sync.dispose();\n    _tvMenu.dispose();\n    super.dispose();')
replace(f, '    final keyboard = HardwareKeyboard.instance;',
        '''    if (c411FireTvMode) {
      if (_tvMenu.handle(event)) return KeyEventResult.handled;
      // The focused option owns OK, but dedicated media keys always retain
      // the v4 playback commands, even while the tools are visible.
      if (_tvMenu.value && fireTvOk(event.logicalKey)) {
        return KeyEventResult.ignored;
      }
    }
    final keyboard = HardwareKeyboard.instance;''')
replace(f, '          widget.child,\n          Positioned(',
        '''          c411FireTvMode
              ? FireTvPlayerMenuScope(controller: _tvMenu, child: widget.child)
              : widget.child,
          Positioned(''')

f = 'lib/features/media/widgets/video_controls_overlay.dart'
replace(f, "import 'package:c411_app/features/media/widgets/autoplay_countdown_toast.dart';",
        "import 'package:c411_app/features/media/widgets/fire_tv_player_menu.dart';\n"
        "import 'package:c411_app/features/media/widgets/autoplay_countdown_toast.dart';")
f = 'lib/features/media/widgets/video_controls_overlay_parts/video_controls_overlay_state.dart'
replace(f, '  Timer? _hideTimer;',
        '''  Timer? _hideTimer;
  FireTvPlayerMenuController? _tvMenu;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final menu = FireTvPlayerMenuScope.maybeOf(context);
    if (identical(menu, _tvMenu)) return;
    _tvMenu?.removeListener(_onTvMenu);
    _tvMenu = menu;
    menu?.addListener(_onTvMenu);
  }

  void _onTvMenu() {
    if (!mounted) return;
    if (_tvMenu?.value == true) {
      _hideTimer?.cancel();
      _setVisible(true);
    } else {
      _startHideTimer();
    }
  }
''')
replace(f, '  void dispose() {\n    _hideTimer?.cancel();',
        '  void dispose() {\n    _tvMenu?.removeListener(_onTvMenu);\n    _hideTimer?.cancel();')
replace(f, '''    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {''',
        '''    _hideTimer?.cancel();
    if (_tvMenu?.value == true) return;
    _hideTimer = Timer(const Duration(seconds: 3), () {''')

f = 'lib/features/media/widgets/video_controls_overlay_parts/bottom_bar.dart'
replace(f, "import 'package:c411_app/features/media/models/series_playback.dart';",
        "import 'package:c411_app/features/media/widgets/fire_tv_player_menu.dart';\n"
        "import 'package:c411_app/features/media/models/series_playback.dart';")
replace(f, '    return VideoOverlayControlsRow(',
        '    return FireTvPlayerTools(child: VideoOverlayControlsRow(')
replace(f, '''      onToggleFullscreen: onToggleFullscreen,
    );''',
        '''      onToggleFullscreen: onToggleFullscreen,
    ));''')

f = 'lib/features/media/widgets/video_controls_overlay_parts/overlay_pressable.dart'
replace(f, "import 'package:material_ui/material_ui.dart';",
        "import 'package:c411_app/features/media/widgets/fire_tv_player_menu.dart';\n"
        "import 'package:material_ui/material_ui.dart';")
replace(f, '''    return Semantics(
      button: true,''',
        '''    return FireTvPlayerButton(
      onActivate: widget.onPressed,
      child: Semantics(
      button: true,''')
replace(f, '''          child: widget.builder(context, _hovered),
        ),
      ),
    );''',
        '''          child: widget.builder(context, _hovered),
        ),
      ),
      ),
    );''')

# The actual track/speed picker is a root PopupRoute. Its own focus takes
# precedence over playback keys, then ordinary Navigator pop restores focus.
f = 'lib/shared/widgets/right_anchored_menu.dart'
imports(f, "import 'package:material_ui/material_ui.dart';", 'fire_tv_mode', 'fire_tv_remote_target')
replace(f, '''                        item: items[i],
                        colors: colors,''',
        '''                        item: items[i],
                        autofocus: i == 0,
                        colors: colors,''')
replace(f, '''    required this.item,
    required this.colors,''',
        '''    required this.item,
    required this.autofocus,
    required this.colors,''')
replace(f, '  final RightAnchoredMenuItem item;',
        '  final RightAnchoredMenuItem item;\n  final bool autofocus;')
replace(f, '''    return InkWell(
      onTap: () {
        onDismiss();
        item.onTap();
      },''',
        '''    void activate() {
      onDismiss();
      item.onTap();
    }
    return FireTvRemoteTarget(
      autofocus: autofocus,
      onActivate: activate,
      child: InkWell(
      canRequestFocus: !c411FireTvMode,
      onTap: activate,''')
replace(f, '''        ),
      ),
    );
  }
}
''',
        '''        ),
      ),
      ),
    );
  }
}
''')

add('test/fire_tv_navigation_v5_local_test.dart', """import 'package:c411_app/features/media/widgets/fire_tv_player_menu.dart';
import 'package:c411_app/features/media/widgets/video_controls_overlay_parts/overlay_pressable.dart';
import 'package:c411_app/shared/widgets/fire_tv_navigation_regions.dart';
import 'package:c411_app/shared/widgets/fire_tv_remote_target.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('top row moves right and activates the actual target once', (tester) async {
    final left = FocusNode();
    final right = FocusNode();
    var activated = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      FireTvHorizontalRegion(child: Row(children: [
        FireTvRemoteTarget(focusNode: left, onActivate: () {},
          child: const SizedBox(width: 80, height: 40)),
        FireTvRemoteTarget(focusNode: right, onActivate: () => activated++,
          child: const SizedBox(width: 80, height: 40)),
      ])),
    )));
    left.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(right.hasPrimaryFocus, isTrue);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select,
        physicalKey: PhysicalKeyboardKey.enter);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select,
        physicalKey: PhysicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select,
        physicalKey: PhysicalKeyboardKey.enter);
    expect(activated, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    left.dispose();
    right.dispose();
  });

  testWidgets('left from a grid that consumes all keys reaches the rail', (tester) async {
    final rail = FocusNode();
    final grid = FocusNode();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      FocusScope(debugLabel: 'c411.shell', child: Row(children: [
        FireTvRemoteTarget(focusNode: rail, onActivate: () {},
          child: const SizedBox(width: 80, height: 40)),
        Expanded(child: FireTvGridExit(
          rowIndex: () => 1, rowCount: () => 2, activateRow: () => true,
          child: Focus(focusNode: grid,
            onKeyEvent: (_, _) => KeyEventResult.handled,
            child: const SizedBox(height: 200)),
        )),
      ])),
    )));
    grid.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(rail.hasPrimaryFocus, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    rail.dispose();
    grid.dispose();
  });

  testWidgets('real overlay buttons activate only in tool mode', (tester) async {
    final menu = FireTvPlayerMenuController();
    var pressed = 0;
    final early = (KeyEvent event) => menu.handle(event)
        ? KeyEventResult.handled : KeyEventResult.ignored;
    FocusManager.instance.addEarlyKeyEventHandler(early);
    addTearDown(() => FocusManager.instance.removeEarlyKeyEventHandler(early));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      FireTvPlayerMenuScope(controller: menu, child: FireTvPlayerTools(
        child: Row(children: [
          OverlayPressable(label: 'Subtitles', onPressed: () {},
            builder: (_, _) => const SizedBox(width: 40, height: 40)),
          OverlayPressable(label: 'Audio', onPressed: () => pressed++,
            builder: (_, _) => const SizedBox(width: 40, height: 40)),
        ]),
      )),
    )));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.pump();
    expect(menu.value, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    expect(pressed, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(menu.value, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    menu.dispose();
  });
}
""")

driver = (work / 'build-firetv-nav4.sh').read_text()
driver_changes = [
    ('test/features/media/widgets/fire_tv_video_remote_local_test.dart\n',
     'test/features/media/widgets/fire_tv_video_remote_local_test.dart test/fire_tv_navigation_v5_local_test.dart\n'),
    ('c411-beta-v0.36.0-firetv-nav4-armeabi-v7a.apk',
     'c411-beta-v0.36.0-firetv-nav5-armeabi-v7a.apk'),
    ('c411-firetv-nav4-aligned-unsigned.apk',
     'c411-firetv-nav5-aligned-unsigned.apk'),
]
for old, new in driver_changes:
    if driver.count(old) != 1:
        raise SystemExit(f'Unexpected v4 build driver anchor: {old!r}; no changes written.')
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
    print('TV navigation v5 source patch already applied.')
(work / 'build-firetv-nav5.sh').write_text(driver)
PY

[[ "$phase" != patch ]] || exit 0
bash "$work/build-firetv-nav5.sh" "$phase"
