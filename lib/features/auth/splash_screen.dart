import 'package:flutter/material.dart';

import '../../shared/ui/map_ui.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: FadeSlideIn(
            offset: const Offset(0, 10),
            child: const AppLogo(size: 76),
          ),
        ),
      );
}
