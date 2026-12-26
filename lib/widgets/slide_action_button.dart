import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Tactile swipe-to-confirm action pill (Rapido/Uber-style zero accidental tap).
class SlideActionButton extends StatefulWidget {
  final String label;
  final Color trackColor;
  final Color thumbColor;
  final Color textColor;
  final IconData icon;
  final bool loading;
  final Future<void> Function()? onCompleted;

  const SlideActionButton({
    super.key,
    required this.label,
    required this.onCompleted,
    this.trackColor = const Color(0xFF16A34A),
    this.thumbColor = Colors.white,
    this.textColor = Colors.white,
    this.icon = Icons.double_arrow_rounded,
    this.loading = false,
  });

  @override
  State<SlideActionButton> createState() => _SlideActionButtonState();
}

class _SlideActionButtonState extends State<SlideActionButton> {
  double _dragPercent = 0.0;
  bool _triggered = false;

  Future<void> _handleEnd() async {
    if (_triggered || widget.loading || widget.onCompleted == null) return;
    if (_dragPercent >= 0.72) {
      setState(() {
        _triggered = true;
        _dragPercent = 1.0;
      });
      HapticFeedback.heavyImpact();
      try {
        await widget.onCompleted!();
      } finally {
        if (mounted) {
          setState(() {
            _triggered = false;
            _dragPercent = 0.0;
          });
        }
      }
    } else {
      setState(() => _dragPercent = 0.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = widget.loading || _triggered;
    return LayoutBuilder(
      builder: (context, constraints) {
        const height = 52.0;
        const thumbSize = 44.0;
        const padding = 4.0;
        final maxTravel = (constraints.maxWidth - thumbSize - padding * 2).clamp(1.0, double.infinity);

        return Container(
          height: height,
          decoration: BoxDecoration(
            color: busy ? widget.trackColor.withAlpha(185) : widget.trackColor,
            borderRadius: BorderRadius.circular(99),
            boxShadow: [
              BoxShadow(
                color: widget.trackColor.withAlpha(65),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 52),
                  child: Text(
                    busy ? 'Please wait...' : widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: widget.textColor,
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: padding + maxTravel * _dragPercent,
                child: GestureDetector(
                  onHorizontalDragUpdate: busy
                      ? null
                      : (details) {
                          final delta = details.delta.dx / maxTravel;
                          setState(() {
                            _dragPercent = (_dragPercent + delta).clamp(0.0, 1.0);
                          });
                        },
                  onHorizontalDragEnd: busy ? null : (_) => _handleEnd(),
                  onHorizontalDragCancel: busy
                      ? null
                      : () => setState(() => _dragPercent = 0.0),
                  child: Container(
                    width: thumbSize,
                    height: thumbSize,
                    decoration: BoxDecoration(
                      color: widget.thumbColor,
                      shape: BoxShape.circle,
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black26,
                          blurRadius: 6,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: busy
                        ? Padding(
                            padding: const EdgeInsets.all(11),
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: widget.trackColor,
                            ),
                          )
                        : Icon(widget.icon, color: widget.trackColor, size: 24),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
