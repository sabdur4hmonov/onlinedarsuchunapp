import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

/// Position the watermark within the bounds of the video surface.
class WatermarkOverlay extends StatefulWidget {
  const WatermarkOverlay({super.key, required this.text, this.random});

  final String text;
  final Random? random;

  @override
  State<WatermarkOverlay> createState() => _WatermarkOverlayState();
}

class _WatermarkOverlayState extends State<WatermarkOverlay> {
  late final Random _random = widget.random ?? Random();
  late Alignment _position;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _position = _nextPosition();
    _scheduleMove();
  }

  Alignment _nextPosition() =>
      Alignment(_random.nextDouble() * 2 - 1, _random.nextDouble() * 2 - 1);

  void _scheduleMove() {
    _timer = Timer(Duration(seconds: 5 + _random.nextInt(4)), () {
      setState(() => _position = _nextPosition());
      _scheduleMove();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Align(
              alignment: _position,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0x66000000),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                  child: Text(
                    widget.text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style:
                        const TextStyle(color: Color(0xB3FFFFFF), fontSize: 11),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
