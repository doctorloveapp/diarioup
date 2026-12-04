import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Keeps one-finger scrolling and text selection available in both readers.
final class AttachmentPinchZoom extends StatefulWidget {
  const AttachmentPinchZoom({super.key, required this.builder});

  final Widget Function(BuildContext, double scale, ScrollPhysics? physics)
  builder;

  @override
  State<AttachmentPinchZoom> createState() => _AttachmentPinchZoomState();
}

final class _AttachmentPinchZoomState extends State<AttachmentPinchZoom> {
  final _touches = <int, Offset>{};
  double _scale = 1;
  double _startScale = 1;
  double? _startDistance;

  double _distance() {
    final points = _touches.values.iterator;
    points.moveNext();
    final first = points.current;
    points.moveNext();
    return (first - points.current).distance;
  }

  void _updateAnchor() {
    final distance = _touches.length >= 2 ? _distance() : 0.0;
    setState(() {
      _startScale = _scale;
      _startDistance = distance > 0 ? distance : null;
    });
  }

  void _remove(PointerEvent event) {
    if (_touches.remove(event.pointer) != null && _startDistance != null) {
      _updateAnchor();
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: (event) {
      if (event.kind != PointerDeviceKind.touch) return;
      _touches[event.pointer] = event.position;
      if (_touches.length == 2) _updateAnchor();
    },
    onPointerMove: (event) {
      if (!_touches.containsKey(event.pointer)) return;
      _touches[event.pointer] = event.position;
      if (_touches.length < 2) return;
      final anchor = _startDistance;
      if (anchor == null) {
        _updateAnchor();
        return;
      }
      final scale = (_startScale * _distance() / anchor).clamp(0.75, 3.0);
      if (scale != _scale) setState(() => _scale = scale);
    },
    onPointerUp: _remove,
    onPointerCancel: _remove,
    child: widget.builder(
      context,
      _scale,
      _startDistance != null ? const NeverScrollableScrollPhysics() : null,
    ),
  );
}
