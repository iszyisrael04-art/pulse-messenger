import 'package:flutter/material.dart';

/// Leaves Back handling to the active page. Nested routes keep Flutter's
/// standard Navigator pop behaviour; HomeScreen handles its own tab history.
class PulseBackGuard extends StatelessWidget {
  const PulseBackGuard({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
