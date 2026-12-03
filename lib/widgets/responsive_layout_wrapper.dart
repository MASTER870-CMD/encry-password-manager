import 'package:flutter/material.dart';

/// Defines the hints passed to the content builder.
class LayoutHints {
  final int crossAxisCount;
  final bool isMobile;
  final bool isTablet;
  final bool isDesktop;

  LayoutHints({
    required this.crossAxisCount,
    this.isMobile = false,
    this.isTablet = false,
    this.isDesktop = false,
  });
}

class ResponsiveLayoutWrapper extends StatelessWidget {
  final WidgetBuilder sidebarBuilder;
  final WidgetBuilder navigationRailBuilder;
  final WidgetBuilder bottomNavigationBarBuilder;
  final Widget Function(BuildContext, LayoutHints) contentBuilder;

  const ResponsiveLayoutWrapper({
    super.key,
    required this.sidebarBuilder,
    required this.navigationRailBuilder,
    required this.bottomNavigationBarBuilder,
    required this.contentBuilder,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double width = constraints.maxWidth;

        // Mobile (< 600px)
        if (width < 600) {
          return Scaffold(
            backgroundColor: Colors.black,
            body: contentBuilder(context, LayoutHints(crossAxisCount: width < 400 ? 1 : 2, isMobile: true)),
            bottomNavigationBar: bottomNavigationBarBuilder(context),
          );
        }
        
        // Tablet (600px - 1024px)
        if (width >= 600 && width <= 1024) {
          return Scaffold(
            backgroundColor: Colors.black,
            body: Row(
              children: [
                navigationRailBuilder(context),
                Expanded(
                  child: contentBuilder(context, LayoutHints(crossAxisCount: width < 800 ? 2 : 3, isTablet: true)),
                ),
              ],
            ),
          );
        }

        // Desktop & TV (> 1024px)
        // Adjust for extreme widths like 4K Smart TVs
        int crossAxisCount = 3;
        if (width > 1200) crossAxisCount = 4;
        if (width > 1600) crossAxisCount = 5;

        return Scaffold(
          backgroundColor: Colors.black,
          body: Row(
            children: [
              sidebarBuilder(context),
              Expanded(
                child: contentBuilder(context, LayoutHints(crossAxisCount: crossAxisCount, isDesktop: true)),
              ),
            ],
          ),
        );
      },
    );
  }
}
