import 'package:flutter/material.dart';

import '../../../core/widgets/launch_splash.dart';
import '../../../core/widgets/watercolor_scaffold.dart';

class AuthGateScreen extends StatelessWidget {
  const AuthGateScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: LaunchPending(
        child: WatercolorScaffold(
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
    );
  }
}
