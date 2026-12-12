import 'package:get/get.dart';

import '../widget/horizontal_safe_area.dart';

enum Side {
  left,
  right,
  fullScreen,
}

class EHPage extends GetPage {
  /// in tablet layout, the side this page on.
  final Side side;

  /// used when pushing a new route to right screen
  final bool offAllBefore;

  EHPage({
    required super.name,
    required GetPageBuilder page,
    this.side = Side.right,
    this.offAllBefore = true,
    super.transition,
    super.popGesture,
  }) : super(
         // The root navigator and the nested ones of the tablet and desktop
         // layouts all build pages from here, so every page stays out of the
         // side insets in every layout. Full screen pages see to it themselves.
         page: side == Side.fullScreen ? page : () => HorizontalSafeArea(child: page()),
       );
}
