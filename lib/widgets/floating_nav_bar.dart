import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme/app_theme.dart';

class NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final int badge;
  const NavItem(this.icon, this.activeIcon, this.label, {this.badge = 0});
}

/// A frosted-glass pill tab bar that floats above content.
///
/// Icons only: one gradient capsule glides between tabs. The whole bar slides
/// away when [visible] is false (e.g. while scrolling down a list).
class FloatingNavBar extends StatelessWidget {
  const FloatingNavBar({
    super.key,
    required this.items,
    required this.index,
    required this.onChanged,
    this.visible = true,
  });

  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onChanged;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom;

    return AnimatedSlide(
      offset: visible ? Offset.zero : const Offset(0, 1.6),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 250),
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, bottom + 14),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(32),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: Container(
                height: 68,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: p.glass,
                  borderRadius: BorderRadius.circular(32),
                  border: Border.all(color: p.border),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.18),
                      blurRadius: 30,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: LayoutBuilder(builder: (context, constraints) {
                  final w = constraints.maxWidth / items.length;
                  return Stack(children: [
                    AnimatedPositionedDirectional(
                      duration: const Duration(milliseconds: 420),
                      curve: Curves.easeInOutCubicEmphasized,
                      start: w * index + (w - 62) / 2,
                      top: 0,
                      bottom: 0,
                      width: 62,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: AppColors.brandGradient,
                          borderRadius: BorderRadius.circular(26),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.4),
                              blurRadius: 14,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Row(children: [
                      for (var i = 0; i < items.length; i++)
                        _NavButton(
                          item: items[i],
                          selected: i == index,
                          onTap: () {
                            if (i != index) HapticFeedback.selectionClick();
                            onChanged(i);
                          },
                        ),
                    ]),
                  ]);
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({required this.item, required this.selected, required this.onTap});

  final NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: item.label,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Center(
            child: Badge(
              isLabelVisible: item.badge > 0 && !selected,
              label: Text('${item.badge}'),
              backgroundColor: AppColors.pink,
              child: AnimatedScale(
                scale: selected ? 1.08 : 1,
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOutCubic,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  child: Icon(
                    selected ? item.activeIcon : item.icon,
                    key: ValueKey(selected),
                    color: selected ? Colors.white : p.textMuted,
                    size: 25,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
