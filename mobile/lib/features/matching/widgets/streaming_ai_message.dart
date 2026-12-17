import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/theme/app_theme_colors.dart';
import 'formatted_ai_message.dart';

/// Smoothly streams an AI assistant message word/chunk-by-chunk like ChatGPT/Claude
/// while preserving markdown formatting and Khmer grapheme clusters safely.
class StreamingAiMessage extends StatefulWidget {
  final String text;
  final bool animate;
  final VoidCallback? onTick;
  final VoidCallback? onCompleted;

  const StreamingAiMessage({
    super.key,
    required this.text,
    required this.animate,
    this.onTick,
    this.onCompleted,
  });

  @override
  State<StreamingAiMessage> createState() => _StreamingAiMessageState();
}

class _StreamingAiMessageState extends State<StreamingAiMessage>
    with SingleTickerProviderStateMixin {
  Timer? _timer;
  late final AnimationController _cursorCtrl;
  int _visibleCount = 0;
  late List<String> _chunks;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _cursorCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    _chunks = _splitIntoSafeChunks(widget.text);

    if (!widget.animate || _chunks.length <= 1) {
      _visibleCount = _chunks.length;
      _done = true;
    } else {
      _cursorCtrl.repeat(reverse: true);
      _startStreaming();
    }
  }

  @override
  void didUpdateWidget(covariant StreamingAiMessage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _timer?.cancel();
      _chunks = _splitIntoSafeChunks(widget.text);
      if (!widget.animate) {
        _visibleCount = _chunks.length;
        _done = true;
        _cursorCtrl.stop();
      } else {
        _visibleCount = 0;
        _done = false;
        _cursorCtrl.repeat(reverse: true);
        _startStreaming();
      }
    }
  }

  /// Splits text by whitespace/punctuation boundaries so Khmer combining vowels
  /// and UTF-16 surrogate pairs (emojis) are NEVER sliced mid-character.
  List<String> _splitIntoSafeChunks(String raw) {
    if (raw.isEmpty) return const [];
    final tokens = <String>[];
    final buf = StringBuffer();
    for (final rune in raw.runes) {
      final ch = String.fromCharCode(rune);
      buf.write(ch);
      if (ch == ' ' || ch == '\n' || ch == '។' || ch == '៕') {
        tokens.add(buf.toString());
        buf.clear();
      }
    }
    if (buf.isNotEmpty) tokens.add(buf.toString());

    // Group tiny tokens so total animation always feels crisp (~0.5s – 1.8s)
    final targetSteps = tokens.length.clamp(12, 42);
    final groupSize = (tokens.length / targetSteps).ceil().clamp(1, 8);
    final grouped = <String>[];
    for (var i = 0; i < tokens.length; i += groupSize) {
      final end = (i + groupSize).clamp(0, tokens.length);
      grouped.add(tokens.sublist(i, end).join());
    }
    return grouped;
  }

  void _startStreaming() {
    _timer?.cancel();
    // Adaptive 26ms frame cadence for buttery 60fps progressive reveal
    _timer = Timer.periodic(const Duration(milliseconds: 26), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_visibleCount >= _chunks.length) {
        _finishNow();
        return;
      }
      setState(() {
        _visibleCount += 1;
      });
      widget.onTick?.call();
      if (_visibleCount >= _chunks.length) {
        _finishNow();
      }
    });
  }

  void _finishNow() {
    _timer?.cancel();
    if (_done) return;
    _done = true;
    _cursorCtrl.stop();
    if (mounted) {
      setState(() {
        _visibleCount = _chunks.length;
      });
    }
    widget.onCompleted?.call();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _cursorCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final visibleText = _done
        ? widget.text
        : _chunks.take(_visibleCount).join();

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: _done ? null : _finishNow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          FormattedAiMessage(text: visibleText.isEmpty ? ' ' : visibleText),
          if (!_done)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: FadeTransition(
                opacity: Tween<double>(begin: 0.25, end: 1.0).animate(_cursorCtrl),
                child: Container(
                  width: 8,
                  height: 14,
                  decoration: BoxDecoration(
                    color: p.accent,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
