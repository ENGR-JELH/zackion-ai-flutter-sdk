import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'icon_data.dart';

/// A dashboard icon by id (`message-circle`, `bot`, `send`, … or
/// `emoji:<char>`), drawn exactly like the website widget.
class ZackionIcon extends StatelessWidget {
  /// Creates the icon.
  const ZackionIcon(this.id,
      {super.key, this.color = Colors.white, this.size = 24});

  /// Icon id from the Style editor.
  final String id;

  /// Stroke color.
  final Color color;

  /// Width and height.
  final double size;

  @override
  Widget build(BuildContext context) {
    if (id.startsWith('emoji:')) {
      return SizedBox.square(
        dimension: size,
        child: Center(
            child: Text(id.substring(6),
                style: TextStyle(fontSize: size * 0.92, height: 1))),
      );
    }
    final inner = zackionIconSvg[id] ?? zackionIconFallbackSvg;
    final svg =
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#000" '
        'stroke-width="2" stroke-linecap="round" stroke-linejoin="round">$inner</svg>';
    return SvgPicture.string(
      svg,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}
