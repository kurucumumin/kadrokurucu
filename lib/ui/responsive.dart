import 'package:flutter/material.dart';

class AppBreakpoints {
  const AppBreakpoints._();

  static const double compact = 600;
  static const double medium = 900;
  static const double expanded = 1200;
}

extension ResponsiveContext on BuildContext {
  Size get screenSize => MediaQuery.sizeOf(this);
  bool get isCompact => screenSize.width < AppBreakpoints.compact;
  bool get isMedium => screenSize.width >= AppBreakpoints.compact && screenSize.width < AppBreakpoints.medium;
  bool get isExpanded => screenSize.width >= AppBreakpoints.medium;

  EdgeInsets get pagePadding {
    final width = screenSize.width;
    if (width < 380) return const EdgeInsets.fromLTRB(10, 12, 10, 28);
    if (width < AppBreakpoints.compact) return const EdgeInsets.fromLTRB(14, 16, 14, 32);
    if (width < AppBreakpoints.medium) return const EdgeInsets.fromLTRB(18, 20, 18, 36);
    return const EdgeInsets.fromLTRB(24, 24, 24, 40);
  }

  double get pageMaxWidth => screenSize.width >= 1400 ? 1180 : 1120;

  double get minimumTouchTarget => 48;
}

class ResponsivePage extends StatelessWidget {
  final Widget child;
  final double? maxWidth;
  final ScrollController? controller;
  final bool primary;

  const ResponsivePage({
    super.key,
    required this.child,
    this.maxWidth,
    this.controller,
    this.primary = true,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      controller: controller,
      primary: controller == null ? primary : false,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: context.pagePadding,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth ?? context.pageMaxWidth),
          child: child,
        ),
      ),
    );
  }
}

class AdaptiveSection extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final double radius;

  const AdaptiveSection({
    super.key,
    required this.child,
    this.padding,
    this.color,
    this.radius = 20,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: padding ?? EdgeInsets.all(context.isCompact ? 14 : 18),
      decoration: BoxDecoration(
        color: color ?? scheme.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: .55)),
      ),
      child: child,
    );
  }
}
