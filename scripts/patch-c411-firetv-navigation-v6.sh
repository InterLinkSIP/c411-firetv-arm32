#!/usr/bin/env bash
# Unofficial C411 Fire TV adaptation; modifications dated 2027-01-01.
# SPDX-License-Identifier: GPL-3.0-only
# Incremental TV navigation v6; requires the verified v5 workspace.
set -euo pipefail
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
phase="${1:-test}"
case "$phase" in patch|test|build) ;; *) die 'usage: bash patch-c411-firetv-navigation-v6.sh [patch|test|build]';; esac
work="$HOME/c411-firetv-build-0360"
src="$work/source/c411-app"
expected=d38d9643a1ed118228645088c613d7fe593b17aec620dd0a2be9c1e3e44b83f8
[[ -f "$work/source-ready.sha256" && "$(cat "$work/source-ready.sha256")" == "$expected" ]] || die 'wrong source workspace'
[[ -s "$work/build-firetv-nav5.sh" && -s "$work/c411-beta-v0.36.0-firetv-nav5-armeabi-v7a.apk" ]] || die 'verified navigation v5 build not found'
cd "$src"
python3 - "$work" <<'PY'
from pathlib import Path
import sys

root = Path.cwd()
work = Path(sys.argv[1])
backups = work / 'firetv-nav6-backups'
changes = {}

def read(file):
    p = root / file
    return changes[p] if p in changes else p.read_text(encoding='utf-8')

def replace(file, old, new):
    p = root / file
    data = read(file)
    if data.count(new) == 1:
        return
    if data.count(old) != 1:
        raise SystemExit(f'Unexpected source in {file}: {old[:120]!r}; no changes written.')
    changes[p] = data.replace(old, new, 1)

def add(file, data):
    p = root / file
    if p.exists():
        if p.read_text(encoding='utf-8') != data:
            raise SystemExit(f'Unexpected existing file {file}; no changes written.')
        return
    changes[p] = data

def imports(file, anchor, *names):
    for name in names:
        line = "import 'package:c411_app/shared/widgets/" + name + ".dart';\n"
        if line not in read(file):
            replace(file, anchor, line + anchor)

# Player navigation: selected tool is a logical cursor, not a Flutter focus
# node. The same real callbacks used by pointer/touch are invoked once.
f = 'lib/features/media/widgets/fire_tv_player_menu.dart'
new_player = """import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:c411_app/shared/widgets/fire_tv_mode.dart';
import 'package:c411_app/shared/widgets/fire_tv_remote_target.dart';

class FireTvPlayerMenuController extends ValueNotifier<bool> {
  FireTvPlayerMenuController() : super(false);
  final selected = ValueNotifier<Object?>(null);
  final _registered = <_FireTvPlayerButtonState>{};
  bool _disposed = false;

  List<_FireTvPlayerButtonState> get _buttons {
    final nodes = _registered.where((b) =>
        b.mounted && b.widget.onActivate != null && b.position != null).toList();
    nodes.sort((a, b) {
      final x = a.position!.dx.compareTo(b.position!.dx);
      return x != 0 ? x : a.position!.dy.compareTo(b.position!.dy);
    });
    return nodes;
  }

  bool get available => !_disposed && _buttons.isNotEmpty;

  void open() {
    if (!available || value) return;
    selected.value = _buttons.first;
    value = true;
  }

  void close() {
    if (!value) return;
    selected.value = null;
    value = false;
  }

  bool handle(KeyEvent event) {
    if (_disposed || event is KeyUpEvent) return false;
    final key = event.logicalKey;
    if (!value) {
      if (key == LogicalKeyboardKey.arrowDown && available) {
        if (event is KeyDownEvent) open();
        return true;
      }
      return false;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      if (event is KeyDownEvent) close();
      return true;
    }
    final nodes = _buttons;
    if (nodes.isEmpty) {
      close();
      return key == LogicalKeyboardKey.arrowDown ||
          key == LogicalKeyboardKey.arrowLeft ||
          key == LogicalKeyboardKey.arrowRight || fireTvOk(key);
    }
    final index = nodes.indexWhere((node) => identical(node, selected.value));
    if (key == LogicalKeyboardKey.arrowDown) return true;
    if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.arrowRight) {
      final next = index < 0 ? 0 :
          (index + (key == LogicalKeyboardKey.arrowRight ? 1 : -1))
              .clamp(0, nodes.length - 1).toInt();
      selected.value = nodes[next];
      return true;
    }
    if (fireTvOk(key)) {
      if (event is KeyDownEvent) {
        final button = nodes[index < 0 ? 0 : index];
        selected.value = button;
        button.widget.onActivate?.call();
      }
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    _disposed = true;
    _registered.clear();
    selected.dispose();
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

class _ToolScope extends InheritedWidget {
  const _ToolScope({required this.menu, required super.child});
  final FireTvPlayerMenuController menu;
  @override
  bool updateShouldNotify(_ToolScope oldWidget) => menu != oldWidget.menu;
}

/// Registration is limited to the actual bottom row of tools.
class FireTvPlayerTools extends StatelessWidget {
  const FireTvPlayerTools({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final menu = FireTvPlayerMenuScope.maybeOf(context);
    if (!c411FireTvMode || menu == null) return child;
    return _ToolScope(menu: menu, child: ExcludeFocus(child: child));
  }
}

class FireTvPlayerButton extends StatefulWidget {
  const FireTvPlayerButton({super.key, required this.child, required this.onActivate});
  final Widget child;
  final VoidCallback? onActivate;
  @override
  State<FireTvPlayerButton> createState() => _FireTvPlayerButtonState();
}

class _FireTvPlayerButtonState extends State<FireTvPlayerButton> {
  FireTvPlayerMenuController? _menu;
  Offset? get position {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize || box.size.isEmpty) {
      return null;
    }
    final p = box.localToGlobal(box.size.center(Offset.zero));
    return p.isFinite ? p : null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final menu = c411FireTvMode
        ? context.dependOnInheritedWidgetOfExactType<_ToolScope>()?.menu : null;
    if (identical(menu, _menu)) return;
    _menu?._registered.remove(this);
    _menu = menu;
    menu?._registered.add(this);
  }

  @override
  void dispose() {
    _menu?._registered.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final menu = _menu;
    if (menu == null) return widget.child;
    return ValueListenableBuilder<Object?>(
      valueListenable: menu.selected,
      builder: (context, chosen, child) {
        final active = identical(chosen, this) && widget.onActivate != null;
        return DecoratedBox(
          key: active ? const ValueKey('fire-tv-player-selected') : null,
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: active ? Border.all(color: Colors.white, width: 3) : null,
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}
"""
if read(f) != new_player:
    if 'tools.traversalDescendants' not in read(f) or 'class FireTvPlayerButton' not in read(f):
        raise SystemExit('Unexpected v5 player controller; no changes written.')
    changes[root / f] = new_player

# A first-action focus stop, independent of Flutter autofocus (which may
# refuse a new autofocus request once the route has an existing focus).
add('lib/shared/widgets/fire_tv_initial_action.dart', """import 'package:flutter/material.dart';
import 'fire_tv_mode.dart';
import 'fire_tv_remote_target.dart';

class FireTvInitialAction extends StatefulWidget {
  const FireTvInitialAction({super.key, required this.onActivate, required this.child});
  final VoidCallback? onActivate;
  final Widget child;
  @override
  State<FireTvInitialAction> createState() => _FireTvInitialActionState();
}

class _FireTvInitialActionState extends State<FireTvInitialAction> {
  final _node = FocusNode(debugLabel: 'TV primary detail action');
  bool _done = false;
  bool _scheduled = false;

  void _schedule() {
    if (!c411FireTvMode || _done || _scheduled || widget.onActivate == null) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted || _done || widget.onActivate == null ||
          !_node.canRequestFocus || _node.context == null) return;
      final route = ModalRoute.of(context);
      if (route != null && !route.isCurrent) return;
      _done = true;
      _node.requestFocus();
      Scrollable.ensureVisible(context, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
    });
  }

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!c411FireTvMode) return widget.child;
    _schedule();
    return FireTvRemoteTarget(
      focusNode: _node,
      onActivate: widget.onActivate,
      child: ExcludeFocus(child: widget.child),
    );
  }
}
""")
f = 'lib/shared/widgets/buttons/app_button.dart'
imports(f, "import 'package:material_ui/material_ui.dart';", 'fire_tv_initial_action', 'fire_tv_mode')
replace(f, '      autofocus: autofocus,', '      autofocus: autofocus && !c411FireTvMode,')
replace(f, '          child: button,', '''          child: autofocus && c411FireTvMode
              ? FireTvInitialAction(
                  onActivate: isDisabled ? null : onPressed,
                  child: button,
                )
              : button,''')
f = 'lib/features/catalog/widgets/video_detail/hero_version_doors.dart'
replace(f, '        autofocus: c411FireTvMode && !streaming,', '        autofocus: c411FireTvMode,')
f = 'lib/features/catalog/widgets/series_resume_door.dart'
imports(f, "import 'package:material_ui/material_ui.dart';", 'fire_tv_mode')
replace(f, '        child: DetailPlayButton(\n          label: preparing', '''        child: DetailPlayButton(
          key: ValueKey(groupId),
          autofocus: c411FireTvMode,
          label: preparing''')
f = 'lib/features/catalog/widgets/video_detail/detail_buttons.dart'
imports(f, "import 'package:material_ui/material_ui.dart';", 'fire_tv_initial_action')
replace(f, '''    this.loading = false,
    this.size = DetailButtonSize.row,
    super.key,
  });

  final IconData icon;

  /// Null draws the glyph alone, on a square.''', '''    this.loading = false,
    this.size = DetailButtonSize.row,
    this.autofocus = false,
    super.key,
  });

  final bool autofocus;
  final IconData icon;

  /// Null draws the glyph alone, on a square.''')
replace(f, '''      CatalogVideoDetailSel.detailPlayButton,
      child: tip == null || tip.isEmpty
          ? body
          : Tooltip(message: tip, child: body),''', '''      CatalogVideoDetailSel.detailPlayButton,
      child: autofocus
          ? FireTvInitialAction(
              onActivate: enabled ? onPressed : null,
              child: tip == null || tip.isEmpty ? body : Tooltip(message: tip, child: body),
            )
          : tip == null || tip.isEmpty ? body : Tooltip(message: tip, child: body),''')

# Header: scope selector and placeholder are real stops, including DPAD OK.
f = 'lib/app/top_bar/omnibox.dart'
imports(f, "import 'package:material_ui/material_ui.dart';", 'fire_tv_remote_target')
replace(f, '''      middle = Text(
        t.app.omnibox.placeholder,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.caption.copyWith(color: colors.textMuted),
      );''', '''      middle = FireTvRemoteTarget(
        onActivate: _openPalette,
        child: Text(
          t.app.omnibox.placeholder,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.caption.copyWith(color: colors.textMuted),
        ),
      );''')
replace(f, "                          child: AppKeycap('${mod}F'),", """                          child: FireTvRemoteTarget(
                            onActivate: () => current == null
                                ? _openPalette()
                                : current.focusNode.requestFocus(),
                            child: AppKeycap('${mod}F'),
                          ),""")
replace(f, '''                            child: GestureDetector(
                              onTap: _openPalette,''', '''                            child: FireTvRemoteTarget(
                              onActivate: _openPalette,
                              child: GestureDetector(
                              onTap: _openPalette,''')
replace(f, '''                                child: AppKeycap('${mod}K'),
                              ),
                            ),''', '''                                child: AppKeycap('${mod}K'),
                              ),
                            ),
                            ),''')
f = 'lib/app/top_bar/omnibox_scope_chip.dart'
imports(f, "import 'package:material_ui/material_ui.dart';", 'fire_tv_mode', 'fire_tv_remote_target')
replace(f, '''            SingleActivator(
              LogicalKeyboardKey.arrowDown,
              includeRepeats: false,
            ): ActivateIntent(),''', '''            SingleActivator(
              LogicalKeyboardKey.arrowDown,
              includeRepeats: false,
            ): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.select, includeRepeats: false): ActivateIntent(),''')
# Keep the existing detector, add a visible outer focus stop only on TV.
replace(f, '''        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,''', '''        child: FireTvRemoteTarget(
          onActivate: _open,
          child: ExcludeFocus(
          excluding: c411FireTvMode,
          child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,''')
replace(f, '''          ),
        ),
      ),
    );
  }
}
''', '''          ),
        ),
        ),
        ),
      ),
    );
  }
}
''')

# Banner and error action doors get explicit focus/activation.
f = 'lib/app/chrome_banner.dart'
imports(f, "import 'package:material_ui/material_ui.dart';", 'fire_tv_remote_target', 'fire_tv_mode', 'fire_tv_navigation_regions')
replace(f, '''            AppTextButton(
              selector: door.selector,
              instance: door.instance,
              label: door.label,
              icon: door.icon,
              size: AppButtonSize.sm,
              variant: AppButtonVariant.neutral,
              onPressed: door.onPressed,
            ),''', '''            FireTvRemoteTarget(
              onActivate: door.onPressed,
              child: ExcludeFocus(
                excluding: c411FireTvMode,
                child: AppTextButton(
                  selector: door.selector,
                  instance: door.instance,
                  label: door.label,
                  icon: door.icon,
                  size: AppButtonSize.sm,
                  variant: AppButtonVariant.neutral,
                  onPressed: door.onPressed,
                ),
              ),
            ),''')
replace(f, '''          child: scope == null || !context.isCompact
              ? whole()
              : ChromeBannerFold(''', '''          child: scope == null || !context.isCompact || c411FireTvMode
              ? FireTvHorizontalRegion(isBanner: true, child: whole())
              : ChromeBannerFold(''')
f = 'lib/shared/widgets/c411_error_view.dart'
imports(f, "import 'package:material_ui/material_ui.dart';", 'fire_tv_remote_target', 'fire_tv_mode')
replace(f, '''              AppTextButton(
                key: retryKey,
                label: context.t.shared.actions.retry,
                icon: AppSymbols.refresh,
                variant: AppButtonVariant.neutral,
                onPressed: onRetry,
              ),''', '''              FireTvRemoteTarget(
                onActivate: onRetry,
                child: ExcludeFocus(
                  excluding: c411FireTvMode,
                  child: AppTextButton(
                    key: retryKey,
                    label: context.t.shared.actions.retry,
                    icon: AppSymbols.refresh,
                    variant: AppButtonVariant.neutral,
                    onPressed: onRetry,
                  ),
                ),
              ),''')

# Region navigation: include hoisted focus, ignore ancestor-sized focus boxes,
# and make the banners reachable directly from the header above them.
f = 'lib/shared/widgets/fire_tv_navigation_regions.dart'
replace(f, '''  const FireTvHorizontalRegion({super.key, required this.child});
  final Widget child;''', '''  const FireTvHorizontalRegion({super.key, required this.child, this.isBanner = false});
  final Widget child;
  final bool isBanner;''')
replace(f, "  final _region = FocusNode(debugLabel: 'TV horizontal region');", """  late final _region = FocusNode(
    debugLabel: widget.isBanner ? 'TV banner region' : 'TV horizontal region',
  );""")
start = '  KeyEventResult _key(KeyEvent event) {\n    if (!_isDirection(event) || !_region.hasFocus)'
end = '\n  @override\n  Widget build(BuildContext context) => !c411FireTvMode ? widget.child : Focus(\n    focusNode: _region,'
if 'bool _inChrome(FocusNode node' not in read(f):
    data = read(f)
    a = data.find(start)
    b = data.find(end, a)
    if a < 0 or b < 0:
        raise SystemExit('Unexpected v5 header navigation; no changes written.')
    new = """  bool _inChrome(FocusNode node, String label) =>
      node.ancestors.any((ancestor) => ancestor.debugLabel == label);

  KeyEventResult _key(KeyEvent event) {
    if (!_isDirection(event)) return KeyEventResult.ignored;
    final current = FocusManager.instance.primaryFocus;
    if (current == null || _popup(current) || _editing(current)) return KeyEventResult.ignored;
    final origin = fireTvFocusRect(current);
    final area = fireTvFocusRect(_region);
    if (origin == null || area == null) return KeyEventResult.ignored;
    final shell = _region.ancestors.whereType<FocusScopeNode>()
        .where((node) => node.debugLabel == 'c411.shell').firstOrNull;
    if (!_region.hasFocus &&
        (shell == null || !current.ancestors.contains(shell) ||
         !area.contains(origin.center) || origin.width >= area.width)) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final right = key == LogicalKeyboardKey.arrowRight;
    final horizontal = right || key == LogicalKeyboardKey.arrowLeft;
    final cross = (!widget.isBanner && key == LogicalKeyboardKey.arrowDown) ||
        (widget.isBanner && key == LogicalKeyboardKey.arrowUp);
    if (!horizontal && !cross) return KeyEventResult.ignored;
    final nodes = horizontal
        ? _region.descendants
        : (shell?.descendants ?? const <FocusNode>[]).where((node) =>
            _inChrome(node, widget.isBanner ? 'TV horizontal region' : 'TV banner region'));
    FocusNode? best;
    var distance = double.infinity;
    for (final node in nodes) {
      if (node == current || node is FocusScopeNode || !node.canRequestFocus ||
          node.skipTraversal || node.ancestors.contains(current) ||
          current.ancestors.contains(node)) continue;
      final rect = fireTvFocusRect(node);
      if (rect == null) continue;
      final dx = rect.center.dx - origin.center.dx;
      final dy = rect.center.dy - origin.center.dy;
      final double score;
      if (horizontal) {
        if (rect.top >= origin.bottom || rect.bottom <= origin.top ||
            dx * (right ? 1 : -1) <= 1) continue;
        score = dx.abs() + dy.abs() * 2;
      } else {
        if (dy * (widget.isBanner ? -1 : 1) <= 0) continue;
        score = dy.abs() * 4 + dx.abs();
      }
      if (score < distance) {
        best = node;
        distance = score;
      }
    }
    if (best == null) return KeyEventResult.ignored;
    _focus(best);
    return KeyEventResult.handled;
  }"""
    changes[root / f] = data[:a] + new + data[b:]

# Keep grid focus after opening a selection, and allow right into the panel.
replace(f, '''      if (widget.activateRow()) return KeyEventResult.handled;''', '''      if (widget.activateRow()) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || current.context == null || !current.canRequestFocus) return;
          final now = FocusManager.instance.primaryFocus;
          if (now == null || !_popup(now)) current.requestFocus();
        });
        return KeyEventResult.handled;
      }''')
replace(f, '''    if (!left && !up && !down) return KeyEventResult.ignored;''', '''    final right = key == LogicalKeyboardKey.arrowRight;
    if (!left && !up && !down && !right) return KeyEventResult.ignored;''')
replace(f, '''      if (left) {
        if (center.dx >= area.left) continue;
        score = (area.left - center.dx) * 2 + (center.dy - area.top).abs();
      } else {''', '''      if (left) {
        if (center.dx >= area.left) continue;
        score = (area.left - center.dx) * 2 + (center.dy - area.top).abs();
      } else if (right) {
        if (center.dx <= area.right ||
            !node.ancestors.any((n) => n.debugLabel == 'TV transfer details')) continue;
        score = (center.dx - area.right) * 2 + (center.dy - area.top).abs();
      } else {''')

# Left from the details panel returns to the transfer table, unless an actual
# control in the same row lies to its left.
add('lib/shared/widgets/fire_tv_rail.dart', """import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'fire_tv_mode.dart';
import 'fire_tv_navigation_regions.dart';

class FireTvRail extends StatelessWidget {
  const FireTvRail({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => !c411FireTvMode ? child : Focus(
    debugLabel: 'TV rail', canRequestFocus: false, skipTraversal: true,
    child: child,
  );
}

class FireTvRailHome extends StatefulWidget {
  const FireTvRailHome({super.key, required this.builder});
  final Widget Function(FocusNode?) builder;
  @override
  State<FireTvRailHome> createState() => _FireTvRailHomeState();
}
class _FireTvRailHomeState extends State<FireTvRailHome> {
  final _node = FocusNode(debugLabel: 'TV rail home');
  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => widget.builder(c411FireTvMode ? _node : null);
}

FocusNode? _homeTarget() {
  if (!c411FireTvMode) return null;
  final current = FocusManager.instance.primaryFocus;
  if (current == null || current.context == null ||
      ModalRoute.of(current.context!) is PopupRoute<dynamic> ||
      current.ancestors.any((node) => node.debugLabel == 'TV rail')) return null;
  final shell = <FocusNode>[current, ...current.ancestors]
      .where((node) => node.debugLabel == 'c411.shell').firstOrNull;
  if (shell == null) return null;
  return shell.descendants.where((node) => node.debugLabel == 'TV rail home' &&
      node.canRequestFocus && node.context != null).firstOrNull;
}

bool fireTvCanReturnHome() => _homeTarget() != null;

bool fireTvReturnHome() {
  final target = _homeTarget();
  if (target == null) return false;
  FocusTraversalPolicy.defaultTraversalRequestFocusCallback(target);
  return true;
}

class FireTvTransferDetails extends StatelessWidget {
  const FireTvTransferDetails({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => !c411FireTvMode ? child : Focus(
    debugLabel: 'TV transfer details', canRequestFocus: false, skipTraversal: true,
    onKeyEvent: (group, event) {
      if ((event is! KeyDownEvent && event is! KeyRepeatEvent) ||
          event.logicalKey != LogicalKeyboardKey.arrowLeft) return KeyEventResult.ignored;
      final current = FocusManager.instance.primaryFocus;
      if (current == null || current.context == null ||
          ModalRoute.of(current.context!) is PopupRoute<dynamic>) return KeyEventResult.ignored;
      final rect = fireTvFocusRect(current);
      if (rect != null && group.traversalDescendants.any((node) {
        final other = fireTvFocusRect(node);
        return node != current && other != null &&
            other.center.dx < rect.center.dx - 1 &&
            other.top < rect.bottom && other.bottom > rect.top;
      })) return KeyEventResult.ignored;
      final shell = group.ancestors.whereType<FocusScopeNode>()
          .where((node) => node.debugLabel == 'c411.shell').firstOrNull;
      final grid = shell?.descendants.where((node) =>
          node.debugLabel == 'TV transfers grid').firstOrNull;
      final target = grid?.traversalDescendants.firstOrNull;
      if (target != null) {
        target.requestFocus();
        return KeyEventResult.handled;
      }
      return fireTvReturnHome() ? KeyEventResult.handled : KeyEventResult.ignored;
    },
    child: child,
  );
}
""")
f = 'lib/app/app_shell_parts/shell_panel_area.dart'
imports(f, "import 'package:material_ui/material_ui.dart';", 'fire_tv_rail')
f = 'lib/app/app_shell_parts/shell_panel_area_parts/shell_panel_area_state.dart'
replace(f, '? TorrentDetailPanel(rowId: selectedId)', '? FireTvTransferDetails(child: TorrentDetailPanel(rowId: selectedId))')
f = 'lib/app/sidebar.dart'
imports(f, "import 'package:flutter_riverpod/flutter_riverpod.dart';", 'fire_tv_rail')
replace(f, '''      SidebarSel.glass,
      child: Container(''', '''      SidebarSel.glass,
      child: FireTvRail(child: Container(''')
replace(f, '''      ),
    );
  }

  Widget _column(''', '''      )),
    );
  }

  Widget _column(''')
replace(f, '''                      child: SidebarItem(
                        icon: AppSymbols.home,
                        label: t.app.sidebar.home,
                        isActive: lit && currentIndex == 5 && !isZenActive,
                        onTap: () => onDestinationSelected(5),
                      ),''', '''                      child: FireTvRailHome(
                        builder: (node) => SidebarItem(
                          focusNode: node,
                          icon: AppSymbols.home,
                          label: t.app.sidebar.home,
                          isActive: lit && currentIndex == 5 && !isZenActive,
                          onTap: () => onDestinationSelected(5),
                        ),
                      ),''')
f = 'lib/app/app_shell_parts/shell_frame.dart'
imports(f, "import 'package:flutter/widgets.dart';", 'fire_tv_rail', 'hover_menu')
replace(f, '''    return context.patchable(
      AppSel.shellSystemBack,
      child: PopScope(
        canPop: !backCascadeWouldAct(context, ref, subscribe: true),
        child: BackButtonListener(
          onBackButtonPressed: () async => runBackCascade(context, ref),
          child: child,
        ),
      ),
    );''', '''    final wouldAct = backCascadeWouldAct(context, ref, subscribe: true);
    return context.patchable(
      AppSel.shellSystemBack,
      child: ListenableBuilder(
        listenable: FocusManager.instance,
        builder: (context, child) => PopScope(
          canPop: !wouldAct && !fireTvCanReturnHome(),
          child: BackButtonListener(
            onBackButtonPressed: () async {
              if (!AppHoverMenu.hasOpenMenu && fireTvReturnHome()) return true;
              return runBackCascade(context, ref);
            },
            child: child!,
          ),
        ),
        child: child,
      ),
    );''')
f = 'lib/core/shortcuts/global_shortcuts.dart'
imports(f, "import 'package:c411_app/core/router/back_cascade.dart';", 'fire_tv_rail', 'hover_menu')
replace(f, '''        runBackCascade(context, ref);
        return null;''', '''        if (AppHoverMenu.hasOpenMenu || !fireTvReturnHome()) {
          runBackCascade(context, ref);
        }
        return null;''')

add('test/fire_tv_navigation_v6_local_test.dart', """import 'package:c411_app/features/media/widgets/fire_tv_player_menu.dart';
import 'package:c411_app/features/media/widgets/video_controls_overlay_parts/overlay_pressable.dart';
import 'package:c411_app/shared/widgets/fire_tv_initial_action.dart';
import 'package:c411_app/shared/widgets/fire_tv_navigation_regions.dart';
import 'package:c411_app/shared/widgets/fire_tv_rail.dart';
import 'package:c411_app/shared/widgets/fire_tv_remote_target.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('bottom selection works without Flutter focus and displays a ring', (tester) async {
    final menu = FireTvPlayerMenuController();
    var audio = 0;
    final early = (KeyEvent event) => menu.handle(event)
        ? KeyEventResult.handled : KeyEventResult.ignored;
    FocusManager.instance.addEarlyKeyEventHandler(early);
    addTearDown(() => FocusManager.instance.removeEarlyKeyEventHandler(early));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      ExcludeFocus(child: FireTvPlayerMenuScope(controller: menu,
        child: FireTvPlayerTools(child: Row(children: [
          OverlayPressable(label: 'Subtitles', onPressed: () {},
            builder: (_, _) => const SizedBox(width: 40, height: 40)),
          OverlayPressable(label: 'Audio', onPressed: () => audio++,
            builder: (_, _) => const SizedBox(width: 40, height: 40)),
        ])),
      )),
    )));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(menu.value, isTrue);
    expect(find.byKey(const ValueKey('fire-tv-player-selected')), findsOneWidget);
    final first = menu.selected.value;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(menu.selected.value, isNot(same(first)));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select, physicalKey: PhysicalKeyboardKey.enter);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select, physicalKey: PhysicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select, physicalKey: PhysicalKeyboardKey.enter);
    expect(audio, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(menu.value, isFalse);
    expect(find.byKey(const ValueKey('fire-tv-player-selected')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    menu.dispose();
  });

  testWidgets('detail action takes focus without playing until OK', (tester) async {
    var plays = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      FireTvInitialAction(onActivate: () => plays++,
        child: const SizedBox(width: 100, height: 40)),
    )));
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'TV primary detail action');
    expect(plays, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    expect(plays, 1);
  });

  testWidgets('down from header reaches retry and disconnect in banner', (tester) async {
    final search = FocusNode();
    final retry = FocusNode();
    final disconnect = FocusNode();
    var pressed = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      FocusScope(debugLabel: 'c411.shell', child: Column(children: [
        FireTvHorizontalRegion(child: Row(children: [
          FireTvRemoteTarget(focusNode: search, onActivate: () {},
            child: const SizedBox(width: 100, height: 40)),
        ])),
        FireTvHorizontalRegion(isBanner: true, child: Row(children: [
          FireTvRemoteTarget(focusNode: retry, onActivate: () {},
            child: const SizedBox(width: 100, height: 40)),
          FireTvRemoteTarget(focusNode: disconnect, onActivate: () => pressed++,
            child: const SizedBox(width: 100, height: 40)),
        ])),
      ])),
    )));
    search.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(retry.hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(disconnect.hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    expect(pressed, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    search.dispose();
    retry.dispose();
    disconnect.dispose();
  });

  testWidgets('back outside rail focuses Home, without activating Home', (tester) async {
    final body = FocusNode();
    var navigated = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      FocusScope(debugLabel: 'c411.shell', child: Row(children: [
        FireTvRail(child: FireTvRailHome(builder: (node) =>
          FireTvRemoteTarget(focusNode: node, onActivate: () => navigated++,
            child: const SizedBox(width: 60, height: 60)))),
        FireTvRemoteTarget(focusNode: body, onActivate: () {},
          child: const SizedBox(width: 200, height: 60)),
      ])),
    )));
    body.requestFocus();
    await tester.pump();
    expect(fireTvReturnHome(), isTrue);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'TV rail home');
    expect(navigated, 0);
    expect(fireTvReturnHome(), isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    body.dispose();
  });
}
""")

driver = (work / 'build-firetv-nav5.sh').read_text(encoding='utf-8')
for old, new in [
    ('test/fire_tv_navigation_v5_local_test.dart\n',
     'test/fire_tv_navigation_v5_local_test.dart test/fire_tv_navigation_v6_local_test.dart\n'),
    ('c411-beta-v0.36.0-firetv-nav5-armeabi-v7a.apk',
     'c411-beta-v0.36.0-firetv-nav6-armeabi-v7a.apk'),
    ('c411-firetv-nav5-aligned-unsigned.apk',
     'c411-firetv-nav6-aligned-unsigned.apk'),
]:
    if driver.count(old) != 1:
        raise SystemExit(f'Unexpected v5 build driver anchor: {old!r}; no changes written.')
    driver = driver.replace(old, new, 1)
for p, content in changes.items():
    if p.exists():
        backup = backups / p.relative_to(root)
        if not backup.exists():
            backup.parent.mkdir(parents=True, exist_ok=True)
            backup.write_bytes(p.read_bytes())
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(content, encoding='utf-8')
    print('Patched:', p.relative_to(root))
if not changes:
    print('TV navigation v6 source patch already applied.')
(work / 'build-firetv-nav6.sh').write_text(driver, encoding='utf-8')
PY
[[ "$phase" != patch ]] || exit 0
bash "$work/build-firetv-nav6.sh" "$phase"
