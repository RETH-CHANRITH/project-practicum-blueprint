import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'ai_robot_avatar.dart';

/// Draggable, iPhone AssistiveTouch-style floating AI Robot bubble.
/// Users can drag it anywhere on screen; on release it smoothly snaps to the
/// nearest horizontal edge. Tapping opens the live AI Career Agent chat.
class FloatingAiBubble extends StatefulWidget {
  final ValueChanged<Offset> onTap;
  final AiRobotEmotion emotion;
  final bool hidden;

  const FloatingAiBubble({
    super.key,
    required this.onTap,
    this.emotion = AiRobotEmotion.happy,
    this.hidden = false,
  });

  @override
  State<FloatingAiBubble> createState() => _FloatingAiBubbleState();
}

class _FloatingAiBubbleState extends State<FloatingAiBubble>
    with SingleTickerProviderStateMixin {
  static const double _bubbleSize = 62.0;
  static const double _edgeMargin = 14.0;

  Offset? _position;
  bool _isDragging = false;
  late final AnimationController _snapController;
  Animation<Offset>? _snapAnimation;

  @override
  void initState() {
    super.initState();
    _snapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    )..addListener(() {
        if (_snapAnimation != null && mounted) {
          setState(() => _position = _snapAnimation!.value);
        }
      });
  }

  @override
  void dispose() {
    _snapController.dispose();
    super.dispose();
  }

  Offset _clampToBounds(Offset raw, Size area, EdgeInsets padding) {
    final minX = _edgeMargin;
    final maxX = (area.width - _bubbleSize - _edgeMargin).clamp(minX, area.width);
    final minY = padding.top + 8.0;
    final maxY = (area.height - _bubbleSize - padding.bottom - 104.0)
        .clamp(minY, area.height);
    return Offset(
      raw.dx.clamp(minX, maxX),
      raw.dy.clamp(minY, maxY),
    );
  }

  void _snapToNearestEdge(Size area, EdgeInsets padding) {
    final current = _position;
    if (current == null) return;

    final clamped = _clampToBounds(current, area, padding);
    final centerX = clamped.dx + _bubbleSize / 2;
    final targetX = centerX < area.width / 2
        ? _edgeMargin
        : (area.width - _bubbleSize - _edgeMargin);
    final target = Offset(targetX, clamped.dy);

    _snapAnimation = Tween<Offset>(begin: clamped, end: target).animate(
      CurvedAnimation(parent: _snapController, curve: Curves.easeOutBack),
    );
    _snapController.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final area = Size(constraints.maxWidth, constraints.maxHeight);
        final padding = MediaQuery.of(context).padding;

        final defaultPos = _clampToBounds(
          Offset(
            area.width - _bubbleSize - _edgeMargin,
            area.height - _bubbleSize - padding.bottom - 122.0,
          ),
          area,
          padding,
        );
        final pos = _position == null
            ? defaultPos
            : _clampToBounds(_position!, area, padding);

        return Stack(
          children: [
            Positioned(
              left: pos.dx,
              top: pos.dy,
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  final box = context.findRenderObject() as RenderBox?;
                  final localCenter = Offset(
                    pos.dx + _bubbleSize / 2,
                    pos.dy + _bubbleSize / 2,
                  );
                  final globalCenter = box != null
                      ? box.localToGlobal(localCenter)
                      : localCenter;
                  widget.onTap(globalCenter);
                },
                onPanStart: (_) {
                  _snapController.stop();
                  HapticFeedback.selectionClick();
                  setState(() {
                    _position ??= defaultPos;
                    _isDragging = true;
                  });
                },
                onPanUpdate: (details) {
                  setState(() {
                    final base = _position ?? defaultPos;
                    _position = _clampToBounds(
                      base + details.delta,
                      area,
                      padding,
                    );
                  });
                },
                onPanEnd: (_) {
                  setState(() => _isDragging = false);
                  _snapToNearestEdge(area, padding);
                },
                onPanCancel: () {
                  setState(() => _isDragging = false);
                  _snapToNearestEdge(area, padding);
                },
                child: IgnorePointer(
                  ignoring: widget.hidden,
                  child: AnimatedOpacity(
                    opacity: widget.hidden ? 0.0 : 1.0,
                    duration: const Duration(milliseconds: 180),
                    child: AnimatedScale(
                      scale: widget.hidden ? 0.5 : (_isDragging ? 1.12 : 1.0),
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      child: Container(
                        width: _bubbleSize,
                        height: _bubbleSize + 8,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF0F172A).withValues(
                                alpha: _isDragging ? 0.24 : 0.14,
                              ),
                              blurRadius: _isDragging ? 20 : 14,
                              spreadRadius: -6,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: AiRobotAvatar(
                          size: 56,
                          emotion: _isDragging
                              ? AiRobotEmotion.excited
                              : widget.emotion,
                          showThinkingDots: true,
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
  }
}
