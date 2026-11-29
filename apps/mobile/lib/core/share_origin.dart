import 'dart:ui';

/// Where the share sheet points on an iPad, where it is a popover and needs an anchor (without one the call fails).
/// The two share seams (`lib/core/data.dart`, `lib/core/backup.dart`) have no widget at hand, so this is the middle of
/// the window; every other platform ignores it.
Rect shareOrigin({FlutterView? view}) {
  view ??= PlatformDispatcher.instance.views.firstOrNull;
  if (view == null) return const Rect.fromLTWH(0, 0, 1, 1);
  final size = view.physicalSize / view.devicePixelRatio;
  return Rect.fromCenter(
    center: Offset(size.width / 2, size.height / 2),
    width: 1,
    height: 1,
  );
}
