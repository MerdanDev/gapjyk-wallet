import 'package:flutter/material.dart';

/// The preset colours offered for a category, as ARGB values. The Material
/// primaries (shade 500) the default categories already use, plus the greys,
/// so a picked preset matches them exactly.
final List<int> kCategoryPalette = [
  for (final color in <Color>[
    Colors.red,
    Colors.pink,
    Colors.purple,
    Colors.deepPurple,
    Colors.indigo,
    Colors.blue,
    Colors.lightBlue,
    Colors.cyan,
    Colors.teal,
    Colors.green,
    Colors.lightGreen,
    Colors.lime,
    Colors.amber,
    Colors.orange,
    Colors.deepOrange,
    Colors.brown,
    Colors.grey,
    Colors.blueGrey,
  ])
    color.toARGB32(),
];
