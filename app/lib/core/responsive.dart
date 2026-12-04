import 'package:flutter/material.dart';

enum LayoutSize {
  compact,
  medium,
  expanded,
}

LayoutSize layoutSizeForWidth(double width) {
  if (width < 600) {
    return LayoutSize.compact;
  }
  if (width <= 1024) {
    return LayoutSize.medium;
  }
  return LayoutSize.expanded;
}

class ResponsiveBuilder extends StatelessWidget {
  const ResponsiveBuilder({
    super.key,
    required this.builder,
  });

  final Widget Function(BuildContext context, LayoutSize size, double width) builder;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        return builder(context, layoutSizeForWidth(width), width);
      },
    );
  }
}
