import 'dart:async';

import 'package:clipboard/clipboard.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:jhentai/src/model/gallery_image_page_url.dart';
import 'package:jhentai/src/model/content_scheme.dart';
import 'package:jhentai/src/model/gallery_url.dart';
import 'package:jhentai/src/pages/details/details_page_logic.dart';
import 'package:jhentai/src/pages/gallery_image/gallery_image_page_logic.dart';
import 'package:jhentai/src/pages/layout/desktop/desktop_layout_page.dart';
import 'package:jhentai/src/pages/layout/mobile_v2/mobile_layout_page_v2.dart';
import 'package:jhentai/src/pages/layout/tablet_v2/tablet_layout_page_v2.dart';
import 'package:jhentai/src/setting/scheme_setting.dart';
import 'package:jhentai/src/setting/style_setting.dart';
import 'package:jhentai/src/setting/user_setting.dart';
import 'package:jhentai/src/service/log.dart';
import 'package:jhentai/src/widget/rotation_suggestion.dart';
import 'package:jhentai/src/widget/scheme_header.dart';
import 'package:jhentai/src/utils/launch_arguments.dart';
import 'package:jhentai/src/utils/toast_util.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:window_manager/window_manager.dart';

import '../mixin/window_widget_mixin.dart';
import '../mixin/login_required_logic_mixin.dart';
import '../model/jh_layout.dart';
import '../routes/routes.dart';
import '../setting/advanced_setting.dart';
import '../utils/route_util.dart';
import '../utils/snack_util.dart';

const int left = 1;
const int right = 2;
const int fullScreen = 3;
const int leftV2 = 4;
const int rightV2 = 5;

Routing leftRouting = Routing();
Routing rightRouting = Routing();

/// Core widget to decide which layout to be applied
class HomePage extends StatefulWidget {
  const HomePage({Key? key}) : super(key: key);

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with LoginRequiredMixin, WindowListener, WindowWidgetMixin, WidgetsBindingObserver {
  /// Komga or PDF left open last time is opened again over the first home of
  /// a run, after the lock page if any; a later home is a switch to a site.
  static bool _ownPageReopened = false;

  StreamSubscription? _intentDataStreamSubscription;
  /// Static: switching back from Komga or PDF builds a new home, which must
  /// not show again the link it has already offered.
  static String? _lastDetectedText;

  late final AppLifecycleListener _listener;
  late final Worker _interfaceTurnsListener;

  @override
  void initState() {
    super.initState();
    final VoidCallback? openRequestedPage = _takeLaunchAction();
    if (!_ownPageReopened) {
      _ownPageReopened = true;
      if (openRequestedPage == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => reopenOwnPage());
      } else {
        // The gallery asked for is what this run is for: Komga or PDF opened
        // again over the home would cover it.
        final ContentScheme? ownPage = schemeSetting.ownPage.value;
        if (ownPage != null) {
          schemeSetting.closeOwnPage(ownPage);
        }
      }
    }
    initToast(context);
    _initSharingIntent();
    _handleUrlInClipBoard();
    if (openRequestedPage != null) {
      // After the first frame, when the navigators exist.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          openRequestedPage();
        }
      });
    }

    _listener = AppLifecycleListener(onResume: _handleUrlInClipBoard);
    WidgetsBinding.instance.addObserver(this);
    _interfaceTurnsListener = ever(interfaceRotation.turns, (_) => relayout());
  }

  /// The window was resized or turned (or the interface within it, above),
  /// which may change the layout that applies. This comes before the
  /// rebuild, while the old layout is still there.
  @override
  void didChangeMetrics() {
    relayout();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _interfaceTurnsListener.dispose();
    super.dispose();
    _intentDataStreamSubscription?.cancel();
    _listener.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return buildWindow(
      child: LayoutBuilder(
        builder: (_, __) => Obx(
          () {
            /// Where the layout changes, relayout() has already moved the
            /// open pages; this keeps [StyleSetting.actualLayout] in step.
            styleSetting.actualLayout = resolveLayoutToApply();

            if (styleSetting.actualLayout == LayoutMode.mobileV2) {
              return MobileLayoutPageV2();
            }

            if (styleSetting.actualLayout == LayoutMode.tabletV2) {
              return TabletLayoutPageV2();
            }

            return DesktopLayoutPage();
          },
        ),
      ),
    );
  }

  /// Listen to share or open urls/text coming from outside the app while the app is in the memory or is closed
  void _initSharingIntent() {
    if (!GetPlatform.isAndroid) {
      return;
    }

    ReceiveSharingIntent.instance.getInitialMedia().then(
      (List<SharedMediaFile> files) {
        if (files.isEmpty) {
          return;
        }

        SharedMediaFile file = files.first;
        if (file.type != SharedMediaType.url && file.type != SharedMediaType.text) {
          return;
        }

        GalleryUrl? galleryUrl = GalleryUrl.tryParse(file.path);
        if (galleryUrl != null) {
          toRoute(
            Routes.details,
            arguments: DetailsPageArgument(galleryUrl: galleryUrl),
            offAllBefore: false,
            preventDuplicates: false,
          );
          return;
        }

        GalleryImagePageUrl? galleryImagePageUrl = GalleryImagePageUrl.tryParse(file.path);
        if (galleryImagePageUrl != null) {
          toRoute(
            Routes.imagePage,
            arguments: GalleryImagePageArgument(galleryImagePageUrl: galleryImagePageUrl),
            offAllBefore: false,
          );
          return;
        }

        toast('Invalid jump link', isShort: false);
      },
    ).whenComplete(() {
      ReceiveSharingIntent.instance.reset();
    });

    _intentDataStreamSubscription = ReceiveSharingIntent.instance.getMediaStream().listen(
      (List<SharedMediaFile> files) {
        if (files.isEmpty) {
          return;
        }

        SharedMediaFile file = files.first;
        if (file.type != SharedMediaType.url && file.type != SharedMediaType.text) {
          return;
        }

        GalleryUrl? galleryUrl = GalleryUrl.tryParse(file.path);
        if (galleryUrl != null) {
          untilRoute(currentRoute: Routes.details, predicate: (route) => route.settings.name != Routes.read);
          toRoute(
            Routes.details,
            arguments: DetailsPageArgument(galleryUrl: galleryUrl),
            offAllBefore: false,
            preventDuplicates: false,
          );
          return;
        }

        GalleryImagePageUrl? galleryImagePageUrl = GalleryImagePageUrl.tryParse(file.path);
        if (galleryImagePageUrl != null) {
          untilRoute(currentRoute: Routes.details, predicate: (route) => route.settings.name != Routes.read);
          toRoute(
            Routes.imagePage,
            arguments: GalleryImagePageArgument(galleryImagePageUrl: galleryImagePageUrl),
            offAllBefore: false,
          );
          return;
        }
      },
      onError: (e) {
        log.error('ReceiveSharingIntent Error!', e);
        log.uploadError(e);
      },
    );
  }

  /// The link given on the command line (`-g <link>`, desktop only), so that
  /// other software can open a gallery in this app. Taken once: a later home
  /// of the same run, after Komga or PDF, must not open it again. With a lock
  /// page the home is first built after unlocking.
  VoidCallback? _takeLaunchAction() {
    if (!GetPlatform.isDesktop || launchArguments.isEmpty) {
      return null;
    }
    final String? link = galleryLinkInLaunchArguments(launchArguments);
    launchArguments = <String>[];
    if (link == null) {
      return null;
    }
    // Validate before deciding whether to discard the saved Komga/PDF page.
    try {
      final GalleryUrl? gallery = GalleryUrl.tryParse(link);
      if (gallery != null) {
        return () => _openGallery(gallery);
      }
      final GalleryImagePageUrl? image = GalleryImagePageUrl.tryParse(link);
      if (image != null) {
        return () => _openImagePage(image);
      }
    } on FormatException {
      // A malformed numeric id can overflow int.parse in the URL parsers.
      return null;
    }
    return null;
  }

  void _openGallery(GalleryUrl galleryUrl) {
    if (!galleryUrl.isEH && !userSetting.hasLoggedIn()) {
      showLoginToast();
      return;
    }
    toRoute(
      Routes.details,
      arguments: DetailsPageArgument(galleryUrl: galleryUrl),
      offAllBefore: false,
      preventDuplicates: false,
    );
  }

  void _openImagePage(GalleryImagePageUrl galleryImagePageUrl) {
    if (!galleryImagePageUrl.isEH && !userSetting.hasLoggedIn()) {
      showLoginToast();
      return;
    }
    toRoute(
      Routes.imagePage,
      arguments: GalleryImagePageArgument(galleryImagePageUrl: galleryImagePageUrl),
      offAllBefore: false,
    );
  }

  /// a gallery url exists in clipboard, show dialog to check whether enter detail page
  void _handleUrlInClipBoard() async {
    if (advancedSetting.enableCheckClipboard.isFalse) {
      return;
    }

    String rawText = await FlutterClipboard.paste();
    GalleryUrl? galleryUrl = GalleryUrl.tryParse(rawText) ?? GalleryUrl.tryParseJmNumber(rawText);
    GalleryImagePageUrl? galleryImagePageUrl = GalleryImagePageUrl.tryParse(rawText);

    if (galleryUrl == null && galleryImagePageUrl == null) {
      return;
    }

    /// show snack only once
    if (rawText == _lastDetectedText) {
      return;
    }

    _lastDetectedText = rawText;
    if (galleryUrl != null) {
      snack(
        'galleryUrlDetected'.tr,
        '${'galleryUrlDetectedHint'.tr}: ${galleryUrl.url}',
        onPressed: () => _openGallery(galleryUrl),
        isShort: true,
      );
    } else if (galleryImagePageUrl != null) {
      snack(
        'galleryUrlDetected'.tr,
        '${'galleryUrlDetectedHint'.tr}: ${galleryImagePageUrl.url}',
        onPressed: () => _openImagePage(galleryImagePageUrl),
        isShort: true,
      );
    }
  }
}
