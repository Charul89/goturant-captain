import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Wins horizontal slide gesture eagerly inside scrollable sheets so vertical
/// drag jitter never cancels an in-progress ride slide action.
class _EagerHorizontalDragGestureRecognizer
    extends HorizontalDragGestureRecognizer {
  _EagerHorizontalDragGestureRecognizer({super.debugOwner});

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

/// Tactile swipe-to-confirm action pill (Rapido/Uber-style: full-track drag + velocity flick support).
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
  double _dragStartLocalX = 0.0;
  double _dragStartPercent = 0.0;
  bool _triggered = false;

  Future<void> _triggerCompletion() async {
    if (_triggered || widget.loading || widget.onCompleted == null) return;
    setState(() {
      _triggered = true;
      _dragPercent = 1.0;
    });
    HapticFeedback.heavyImpact();
    try {
      await widget.onCompleted!();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFDC2626),
            content: Text(
              e.toString().replaceFirst('Exception: ', '').trim().isNotEmpty
                  ? e.toString().replaceFirst('Exception: ', '').trim()
                  : 'Action failed. Please try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _triggered = false;
          _dragPercent = 0.0;
        });
      }
    }
  }

  void _handleDragEnd(DragEndDetails details) {
    if (_triggered || widget.loading || widget.onCompleted == null) return;
    final velocity = details.primaryVelocity ?? 0.0;
    if (_dragPercent >= 0.45 || (velocity > 120 && _dragPercent >= 0.16)) {
      _triggerCompletion();
    } else {
      setState(() => _dragPercent = 0.0);
    }
  }

  void _handleDragCancel() {
    if (_triggered || widget.loading || widget.onCompleted == null) return;
    if (_dragPercent >= 0.48) {
      _triggerCompletion();
    } else if (mounted) {
      setState(() => _dragPercent = 0.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = widget.loading || _triggered;
    return LayoutBuilder(
      builder: (context, constraints) {
        const height = 54.0;
        const thumbSize = 46.0;
        const padding = 4.0;
        final maxTravel = (constraints.maxWidth - thumbSize - padding * 2)
            .clamp(1.0, double.infinity);
        final thumbLeft = padding + maxTravel * _dragPercent;

        return RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: busy
              ? const <Type, GestureRecognizerFactory>{}
              : <Type, GestureRecognizerFactory>{
                  _EagerHorizontalDragGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                          _EagerHorizontalDragGestureRecognizer>(
                    () => _EagerHorizontalDragGestureRecognizer(debugOwner: this),
                    (_EagerHorizontalDragGestureRecognizer instance) {
                      instance
                        ..onStart = (details) {
                          _dragStartLocalX = details.localPosition.dx;
                          final initial =
                              ((details.localPosition.dx - thumbSize / 2) /
                                      maxTravel)
                                  .clamp(0.0, 1.0);
                          // Allow fast swipes without snapping backward to 0.04
                          _dragStartPercent = initial <= 0.55 ? initial : 0.05;
                          setState(() => _dragPercent = _dragStartPercent);
                        }
                        ..onUpdate = (details) {
                          final moved = details.localPosition.dx - _dragStartLocalX;
                          final next = (_dragStartPercent + (moved / maxTravel))
                              .clamp(0.0, 1.0);
                          setState(() => _dragPercent = next);
                        }
                        ..onEnd = _handleDragEnd
                        ..onCancel = _handleDragCancel;
                    },
                  ),
                },
          child: Container(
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
                if (_dragPercent > 0.01)
                  Container(
                    width: (thumbLeft + thumbSize + padding)
                        .clamp(thumbSize, constraints.maxWidth),
                    height: height,
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(38),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 54),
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
                  left: thumbLeft,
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
              ],
            ),
          ),
        );
      },
    );
  }
}
