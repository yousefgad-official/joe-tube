import 'package:flutter/material.dart';

/// Brand assets come from the JOE TUBE identity kit (01_Logos / PNG).
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.height = 28, this.lightBackground = false});

  final double height;
  final bool lightBackground;

  @override
  Widget build(BuildContext context) {
    final String asset = lightBackground
        ? 'assets/images/JoeTube_Logo_Horizontal_LightBackground.png'
        : 'assets/images/JoeTube_Logo_Horizontal.png';
    return Image.asset(
      asset,
      height: height,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      errorBuilder: (BuildContext context, Object error, StackTrace? stack) => Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.play_circle_fill, color: Theme.of(context).colorScheme.primary, size: height),
          const SizedBox(width: 8),
          Text('JOE TUBE', style: Theme.of(context).textTheme.titleMedium?.copyWith(letterSpacing: 1.2)),
        ],
      ),
    );
  }
}

class BrandSymbol extends StatelessWidget {
  const BrandSymbol({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/images/JoeTube_Symbol.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorBuilder: (BuildContext context, Object error, StackTrace? stack) =>
          Icon(Icons.play_circle_fill, size: size, color: Theme.of(context).colorScheme.primary),
    );
  }
}
