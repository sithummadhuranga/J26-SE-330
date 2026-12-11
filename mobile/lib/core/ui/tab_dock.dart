import 'package:flutter/material.dart';

import '../theme.dart';
import 'glass.dart';
import 'icons.dart';
import 'pressable.dart';

@immutable
class DockTab {
  const DockTab({required this.label, required this.icon, required this.selectedIcon});
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// The four tabs from the prototype, in order.
const woundTabs = [
  DockTab(label: 'Home', icon: WoundIcons.home, selectedIcon: WoundIcons.homeFill),
  DockTab(label: 'Patients', icon: WoundIcons.patients, selectedIcon: WoundIcons.patientsFill),
  DockTab(label: 'History', icon: WoundIcons.clock, selectedIcon: WoundIcons.clockFill),
  DockTab(label: 'Profile', icon: WoundIcons.person, selectedIcon: WoundIcons.personFill),
];

/// The floating glass tab bar with the round primary action beside it (`.tabdock`).
/// [mini] is the collapsed form after scrolling (52 px, icons only).
class FloatingTabDock extends StatelessWidget {
  const FloatingTabDock({
    super.key,
    required this.currentIndex,
    required this.onSelect,
    required this.onPrimary,
    this.tabs = woundTabs,
    this.mini = false,
    this.primaryIcon = WoundIcons.camera,
    this.primaryLabel = 'Start assessment',
  });

  final int currentIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onPrimary;
  final List<DockTab> tabs;
  final bool mini;
  final IconData primaryIcon;
  final String primaryLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final duration = reduce ? Duration.zero : WoundMotion.long;
    final height = mini ? 52.0 : 64.0;
    final bottom = MediaQuery.paddingOf(context).bottom;

    // Tab bars don't scale with text size (HIG); the accessibility label carries the name.
    return MediaQuery.withNoTextScaling(
      child: Padding(
        padding: EdgeInsets.fromLTRB(14, 0, 14, bottom > 16 ? bottom - 8 : 8),
        child: Row(
          children: [
            Expanded(
              child: GlassSurface(
                child: AnimatedContainer(
                  duration: duration,
                  curve: WoundMotion.spring,
                  height: height,
                  padding: const EdgeInsets.all(5),
                  child: Semantics(
                    container: true,
                    explicitChildNodes: true,
                    label: 'Tabs',
                    child: Row(
                      children: [
                        for (var i = 0; i < tabs.length; i++)
                          Expanded(child: _TabButton(tab: tabs[i], on: i == currentIndex, mini: mini, onTap: () => onSelect(i))),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Pressable(
              onPressed: onPrimary,
              semanticLabel: primaryLabel,
              borderRadius: BorderRadius.circular(height / 2),
              child: AnimatedContainer(
                duration: duration,
                curve: WoundMotion.spring,
                width: height,
                height: height,
                decoration: BoxDecoration(
                  color: t.tint,
                  shape: BoxShape.circle,
                  boxShadow: const [BoxShadow(color: Color(0x2E000000), blurRadius: 2, offset: Offset(0, 1))],
                ),
                child: Icon(primaryIcon, size: 28, color: t.onTint),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({required this.tab, required this.on, required this.mini, required this.onTap});

  final DockTab tab;
  final bool on;
  final bool mini;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = on ? t.tint : t.label;
    return Pressable(
      onPressed: onTap,
      selected: on,
      semanticLabel: tab.label,
      excludeChildSemantics: true,
      borderRadius: BorderRadius.circular(WoundRadii.pill),
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : WoundMotion.medium,
        curve: WoundMotion.spring,
        decoration: BoxDecoration(
          color: on ? t.fill : Colors.transparent,
          borderRadius: BorderRadius.circular(WoundRadii.pill),
        ),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(on ? tab.selectedIcon : tab.icon, size: 25, color: color),
            if (!mini) ...[
              const SizedBox(height: 1),
              Text(tab.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: WoundText.tab.copyWith(color: color)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Where the phone's data stands, shown in the sync pill and on the Sync screen.
enum SyncStatus { savedOnPhone, syncing, synced, offline, signInNeeded }

/// The glass sync pill in the top-right of tab roots (`.gcap`). Full ("On this phone") on large titles,
/// icon-only when the nav collapses or text is very large.
class SyncPill extends StatefulWidget {
  const SyncPill({super.key, required this.status, required this.onPressed, this.compact = false});

  final SyncStatus status;
  final VoidCallback onPressed;
  final bool compact;

  static String textFor(SyncStatus s) => switch (s) {
    SyncStatus.savedOnPhone => 'On this phone',
    SyncStatus.syncing => 'Syncing',
    SyncStatus.synced => 'Synced',
    SyncStatus.offline => 'Offline',
    SyncStatus.signInNeeded => 'Sign-in needed',
  };

  static IconData iconFor(SyncStatus s) => switch (s) {
    SyncStatus.savedOnPhone => WoundIcons.phone,
    SyncStatus.syncing => WoundIcons.sync,
    SyncStatus.synced => WoundIcons.cloudCheck,
    SyncStatus.offline => WoundIcons.cloudSlash,
    SyncStatus.signInNeeded => WoundIcons.personAlert,
  };

  @override
  State<SyncPill> createState() => _SyncPillState();
}

class _SyncPillState extends State<SyncPill> with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncSpin();
  }

  @override
  void didUpdateWidget(SyncPill old) {
    super.didUpdateWidget(old);
    _syncSpin();
  }

  void _syncSpin() {
    final spin = widget.status == SyncStatus.syncing && !MediaQuery.disableAnimationsOf(context);
    if (spin && !_spin.isAnimating) {
      _spin.repeat();
    } else if (!spin && _spin.isAnimating) {
      _spin.stop();
      _spin.value = 0;
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = switch (widget.status) {
      SyncStatus.savedOnPhone => t.label,
      SyncStatus.syncing => t.tint,
      SyncStatus.synced => t.success,
      SyncStatus.offline => t.secondaryLabel,
      SyncStatus.signInNeeded => t.warning,
    };
    final text = SyncPill.textFor(widget.status);
    final spoken = widget.status == SyncStatus.savedOnPhone ? 'Saved on this phone' : text;
    final icon = RotationTransition(
      turns: _spin,
      child: Icon(SyncPill.iconFor(widget.status), size: 17, color: color),
    );

    return Pressable(
      onPressed: widget.onPressed,
      semanticLabel: 'Sync status: $spoken. Open sync.',
      excludeChildSemantics: true,
      borderRadius: BorderRadius.circular(22),
      child: GlassSurface(
        child: Container(
          height: 44,
          constraints: const BoxConstraints(minWidth: 44),
          padding: widget.compact ? EdgeInsets.zero : const EdgeInsets.only(left: 12, right: 14),
          alignment: Alignment.center,
          child: widget.compact
              ? icon
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    icon,
                    const SizedBox(width: 6),
                    Text(
                      text,
                      maxLines: 1,
                      style: WoundText.subhead.copyWith(fontSize: 14, fontWeight: FontWeight.w600, color: color),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
