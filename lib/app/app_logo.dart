import 'package:flutter/widgets.dart';

class AppLogo extends StatelessWidget {
  const AppLogo({this.size = 36, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * 0.28),
    child: Image.asset(
      'assets/icons/logo.png',
      key: const Key('doitstill-logo'),
      width: size,
      height: size,
      fit: BoxFit.cover,
      semanticLabel: 'DoItStill logo',
    ),
  );
}
