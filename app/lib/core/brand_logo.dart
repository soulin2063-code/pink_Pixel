import 'package:flutter/material.dart';

enum BrandLogoVariant { full, wordmark, mark }

class BrandLogo extends StatelessWidget {
  const BrandLogo({
    super.key,
    this.variant = BrandLogoVariant.full,
    this.height = 36,
  });

  final BrandLogoVariant variant;
  final double height;

  @override
  Widget build(BuildContext context) {
    final onDark = Theme.of(context).brightness == Brightness.dark;
    final asset = onDark
        ? 'assets/brand/logo-full-on-dark.png'
        : 'assets/brand/logo-full-color.png';
    return Image.asset(
      asset,
      height: height,
      fit: BoxFit.contain,
      alignment: AlignmentDirectional.centerStart,
      filterQuality: FilterQuality.high,
      errorBuilder: (context, error, stackTrace) => Semantics(
        label: 'U.events',
        child: Text(
          'U.events',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
      ),
    );
  }
}
