import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The WCAG 2 contrast ratio of [a] drawn on [b], from 1 to 21.
///
/// A colour that is not opaque is composited over [b] first, as it is drawn.
double contrastRatio(Color a, Color b) {
  final front = Color.alphaBlend(a, b).computeLuminance();
  final back = b.computeLuminance();

  return (math.max(front, back) + 0.05) / (math.min(front, back) + 0.05);
}
