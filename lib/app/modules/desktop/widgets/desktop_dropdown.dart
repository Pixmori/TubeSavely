import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../theme/app_colors.dart';

/// 桌面端下拉选项数据
class DesktopDropdownItem<T> {
  const DesktopDropdownItem({
    required this.value,
    required this.label,
  });

  final T value;
  final String label;
}

/// 桌面端精致下拉选择框（带悬停高亮、展开动画、选中勾选与防遮挡定位）
class DesktopDropdown<T> extends StatefulWidget {
  const DesktopDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.enabled = true,
    this.compact = false,
    this.accentColor,
    this.minMenuWidth = 140,
  });

  final T value;
  final List<DesktopDropdownItem<T>> items;
  final ValueChanged<T>? onChanged;
  final bool enabled;
  final bool compact;
  final Color? accentColor;
  final double minMenuWidth;

  @override
  State<DesktopDropdown<T>> createState() => _DesktopDropdownState<T>();
}

class _DesktopDropdownState<T> extends State<DesktopDropdown<T>>
    with SingleTickerProviderStateMixin {
  final LayerLink _layerLink = LayerLink();
  OverlayEntry? _overlayEntry;
  bool _isHovered = false;
  bool get _isOpen => _overlayEntry != null;

  late final AnimationController _animController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 140),
  );
  late final Animation<double> _fadeAnim = CurvedAnimation(
    parent: _animController,
    curve: Curves.easeOutCubic,
  );
  late final Animation<double> _scaleAnim = Tween<double>(
    begin: 0.95,
    end: 1.0,
  ).animate(_fadeAnim);

  @override
  void dispose() {
    _removeOverlay(immediate: true);
    _animController.dispose();
    super.dispose();
  }

  void _toggleMenu() {
    if (!widget.enabled || widget.onChanged == null || widget.items.isEmpty) {
      return;
    }
    if (_isOpen) {
      _removeOverlay();
    } else {
      _showOverlay();
    }
  }

  void _showOverlay() {
    final renderBox = context.findRenderObject() as RenderBox?;
    final overlay = Overlay.maybeOf(context);
    if (renderBox == null || overlay == null) return;

    final triggerSize = renderBox.size;
    final triggerPos = renderBox.localToGlobal(Offset.zero);
    final screenSize = MediaQuery.sizeOf(context);
    final estimatedMenuHeight =
        (widget.items.length * (widget.compact ? 30.0 : 34.0) + 12.0)
            .clamp(48.0, 260.0);
    final spaceBelow = screenSize.height - (triggerPos.dy + triggerSize.height);
    final openUpward = spaceBelow < estimatedMenuHeight + 16 &&
        triggerPos.dy > estimatedMenuHeight + 16;

    final menuWidth = triggerSize.width > widget.minMenuWidth
        ? triggerSize.width
        : widget.minMenuWidth;
    final alignRight = triggerPos.dx + menuWidth > screenSize.width - 12 &&
        triggerPos.dx + triggerSize.width - menuWidth >= 12;

    final targetAnchor = openUpward
        ? (alignRight ? Alignment.topRight : Alignment.topLeft)
        : (alignRight ? Alignment.bottomRight : Alignment.bottomLeft);
    final followerAnchor = openUpward
        ? (alignRight ? Alignment.bottomRight : Alignment.bottomLeft)
        : (alignRight ? Alignment.topRight : Alignment.topLeft);

    _overlayEntry = OverlayEntry(
      builder: (overlayContext) {
        final theme = Theme.of(overlayContext);
        final accent = widget.accentColor ?? AppColors.primary;
        final isDark = theme.brightness == Brightness.dark;

        return Stack(
          children: [
            // 点击空白处关闭
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _removeOverlay,
              ),
            ),
            CompositedTransformFollower(
              link: _layerLink,
              showWhenUnlinked: false,
              targetAnchor: targetAnchor,
              followerAnchor: followerAnchor,
              offset: Offset(0, openUpward ? -5 : 5),
              child: KeyboardListener(
                focusNode: FocusNode()..requestFocus(),
                onKeyEvent: (event) {
                  if (event is KeyDownEvent &&
                      event.logicalKey == LogicalKeyboardKey.escape) {
                    _removeOverlay();
                  }
                },
                child: FadeTransition(
                  opacity: _fadeAnim,
                  child: ScaleTransition(
                    scale: _scaleAnim,
                    alignment: followerAnchor,
                    child: Material(
                      color: Colors.transparent,
                      child: Container(
                        width: menuWidth,
                        constraints: const BoxConstraints(maxHeight: 260),
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: isDark ? 0.14 : 0.1),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black
                                  .withValues(alpha: isDark ? 0.36 : 0.14),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: widget.items.map((item) {
                              final isSelected = item.value == widget.value;
                              return _DropdownMenuRow(
                                label: item.label,
                                isSelected: isSelected,
                                compact: widget.compact,
                                accentColor: accent,
                                onTap: () {
                                  _removeOverlay();
                                  widget.onChanged?.call(item.value);
                                },
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );

    overlay.insert(_overlayEntry!);
    _animController.forward(from: 0);
    if (mounted) setState(() {});
  }

  void _removeOverlay({bool immediate = false}) {
    final entry = _overlayEntry;
    if (entry == null) return;
    _overlayEntry = null;
    if (immediate) {
      entry.remove();
    } else {
      _animController.reverse().whenComplete(() {
        entry.remove();
      });
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = widget.accentColor ?? AppColors.primary;
    final currentItem = widget.items.where((e) => e.value == widget.value).firstOrNull ??
        (widget.items.isNotEmpty ? widget.items.first : null);
    final label = currentItem?.label ?? '';

    final height = widget.compact ? 26.0 : 32.0;
    final radius = widget.compact ? 6.0 : 8.0;
    final fontSize = widget.compact ? 11.5 : 12.5;

    final borderColor = !widget.enabled
        ? theme.colorScheme.onSurface.withValues(alpha: 0.08)
        : _isOpen
            ? accent.withValues(alpha: 0.7)
            : _isHovered
                ? theme.colorScheme.onSurface.withValues(alpha: 0.28)
                : widget.compact
                    ? accent.withValues(alpha: 0.28)
                    : theme.colorScheme.onSurface.withValues(alpha: 0.14);

    final bgColor = !widget.enabled
        ? theme.colorScheme.onSurface.withValues(alpha: 0.03)
        : widget.compact
            ? accent.withValues(alpha: _isHovered || _isOpen ? 0.14 : 0.08)
            : theme.colorScheme.onSurface
                .withValues(alpha: _isHovered || _isOpen ? 0.06 : 0.03);

    return CompositedTransformTarget(
      link: _layerLink,
      child: MouseRegion(
        cursor: widget.enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _toggleMenu,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            height: height,
            padding: EdgeInsets.symmetric(horizontal: widget.compact ? 8 : 10),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(
                color: borderColor,
                width: _isOpen ? 1.2 : 1.0,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: fontSize,
                      fontWeight:
                          widget.compact ? FontWeight.w600 : FontWeight.w500,
                      color: widget.enabled
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.onSurface.withValues(alpha: 0.4),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                AnimatedRotation(
                  turns: _isOpen ? 0.5 : 0.0,
                  duration: const Duration(milliseconds: 140),
                  child: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: widget.compact ? 14 : 16,
                    color: _isOpen
                        ? accent
                        : theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DropdownMenuRow extends StatefulWidget {
  const _DropdownMenuRow({
    required this.label,
    required this.isSelected,
    required this.compact,
    required this.accentColor,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final bool compact;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  State<_DropdownMenuRow> createState() => _DropdownMenuRowState();
}

class _DropdownMenuRowState extends State<_DropdownMenuRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bg = widget.isSelected
        ? widget.accentColor.withValues(alpha: 0.12)
        : _hovered
            ? theme.colorScheme.onSurface.withValues(alpha: 0.06)
            : Colors.transparent;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          height: widget.compact ? 28 : 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: widget.compact ? 11.5 : 12.5,
                    fontWeight:
                        widget.isSelected ? FontWeight.w600 : FontWeight.w400,
                    color: widget.isSelected
                        ? widget.accentColor
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ),
              if (widget.isSelected) ...[
                const SizedBox(width: 8),
                Icon(
                  Icons.check_rounded,
                  size: 14,
                  color: widget.accentColor,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
