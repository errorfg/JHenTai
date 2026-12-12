import 'package:flutter/material.dart';

import '../config/ui_config.dart';
import '../utils/iphone_duo.dart';

/// Keeps a page out of the left and right system insets, such as a display
/// cutout or the navigation bar of a device held sideways. The insets are
/// painted with the page background, so the page still looks edge to edge.
///
/// [AppBar] and [ListTile] avoid these insets by themselves; page bodies of
/// our own do not, so [EHPage] applies this to every page that is not full
/// screen instead of each page doing it. Top and bottom insets stay with the
/// page, so that lists keep scrolling under the home indicator.
///
/// Not on iPhone Duo: its side inset is the vertical bar, which the pages
/// there are laid out around on purpose (IPhoneDuoBar).
class HorizontalSafeArea extends StatelessWidget {
  const HorizontalSafeArea({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (isIPhoneDuo) {
      return child;
    }
    return ColoredBox(
      color: UIConfig.backGroundColor(context),
      child: SafeArea(top: false, bottom: false, child: child),
    );
  }
}
