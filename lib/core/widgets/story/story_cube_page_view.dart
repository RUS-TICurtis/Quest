import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Instagram/WhatsApp-style 3D Cube horizontal [PageView] transition between
/// different users' story decks.
class StoryCubePageView extends StatefulWidget {
  final PageController controller;
  final int itemCount;
  final ValueChanged<int>? onPageChanged;
  final IndexedWidgetBuilder itemBuilder;

  const StoryCubePageView({
    super.key,
    required this.controller,
    required this.itemCount,
    required this.itemBuilder,
    this.onPageChanged,
  });

  @override
  State<StoryCubePageView> createState() => _StoryCubePageViewState();
}

class _StoryCubePageViewState extends State<StoryCubePageView> {
  double _currentPage = 0.0;

  @override
  void initState() {
    super.initState();
    _currentPage = widget.controller.initialPage.toDouble();
    widget.controller.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(covariant StoryCubePageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onScroll);
      widget.controller.addListener(_onScroll);
    }
  }

  void _onScroll() {
    if (!mounted || !widget.controller.hasClients) return;
    final page = widget.controller.page ?? _currentPage;
    if (page != _currentPage) {
      setState(() => _currentPage = page);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onScroll);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PageView.builder(
      controller: widget.controller,
      itemCount: widget.itemCount,
      onPageChanged: widget.onPageChanged,
      itemBuilder: (context, index) {
        final delta = index - _currentPage;
        final child = widget.itemBuilder(context, index);

        // No transform needed when resting cleanly on the active page.
        if (delta.abs() < 0.001) return child;

        final isLeaving = delta < 0;
        final clamped = delta.clamp(-1.0, 1.0);
        // Subtle 3D cube rotation (~60 degrees max) with perspective depth.
        final angle = clamped * (math.pi / 3.0);

        final matrix = Matrix4.identity()
          ..setEntry(3, 2, 0.0012)
          ..rotateY(angle);

        return Transform(
          alignment: isLeaving ? Alignment.centerRight : Alignment.centerLeft,
          transform: matrix,
          child: child,
        );
      },
    );
  }
}
