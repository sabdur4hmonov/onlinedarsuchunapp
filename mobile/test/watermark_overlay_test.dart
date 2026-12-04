import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student/widgets/watermark_overlay.dart';

void main() {
  testWidgets('watermark moves within the video and passes through taps',
      (tester) async {
    const videoKey = ValueKey('video');
    const text = '+998901234567 | ID: 4cd6c2f6-d191-46c3-860e-72188d600c27';
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: SizedBox(
          key: videoKey,
          width: 240,
          height: 135,
          child: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
              ),
              WatermarkOverlay(text: text, random: Random(47)),
            ],
          ),
        ),
      ),
    ));
    final area = tester.getRect(find.byKey(videoKey));
    final label = find.text(text);
    final first = tester.getRect(label);
    expect(area.contains(first.topLeft), isTrue);
    expect(area.contains(first.bottomRight), isTrue);
    await tester.tapAt(first.center);
    expect(taps, 1);

    await tester.pump(const Duration(seconds: 4));
    expect(tester.getRect(label), first);
    await tester.pump(const Duration(seconds: 4));
    final moved = tester.getRect(label);
    expect(moved, isNot(first));
    expect(area.contains(moved.topLeft), isTrue);
    expect(area.contains(moved.bottomRight), isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
