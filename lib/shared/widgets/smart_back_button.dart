import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Reliable back arrow button that pops the navigation stack when possible
/// or navigates cleanly to [fallbackRoute] (safe for `context.go` & deep links).
class SmartBackButton extends StatelessWidget {
  const SmartBackButton({
    super.key,
    this.fallbackRoute = '/home',
    this.color,
  });

  final String fallbackRoute;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Back',
      onPressed: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(fallbackRoute);
        }
      },
      icon: Icon(Icons.arrow_back_rounded, color: color),
    );
  }
}
