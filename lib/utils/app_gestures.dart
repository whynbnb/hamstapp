import 'package:flutter/material.dart';

import '../screens/app_detail_screen.dart';
import '../state/app_state.dart';
import 'actions.dart';

/// Tap / long-press callbacks for an app item under the current
/// [AppGestureMode]. One of them launches the app, the other opens its details.
///
/// [onDetail] lets a caller customise how details open (the wide apps screen
/// shows them in the side pane). [before] runs before either action, e.g. to
/// close a bottom sheet that hosts the row.
({VoidCallback onTap, VoidCallback onLongPress}) appItemGestures(
  BuildContext context,
  AppState state,
  String packageName, {
  bool fromTileBoard = false,
  VoidCallback? onDetail,
  VoidCallback? before,
}) {
  void launch() {
    before?.call();
    launchApp(context, packageName);
  }

  void details() {
    before?.call();
    openAppDetails(
      context,
      packageName,
      fromTileBoard: fromTileBoard,
      onDetail: onDetail,
    );
  }

  final tapLaunches = state.appGestureMode == AppGestureMode.tapLaunch;
  return (
    onTap: tapLaunches ? launch : details,
    onLongPress: tapLaunches ? details : launch,
  );
}

/// Opens the details page for [packageName], or runs [onDetail] when the
/// caller shows details another way.
void openAppDetails(
  BuildContext context,
  String packageName, {
  bool fromTileBoard = false,
  VoidCallback? onDetail,
}) {
  if (onDetail != null) {
    onDetail();
    return;
  }
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => AppDetailScreen(
        packageName: packageName,
        fromTileBoard: fromTileBoard,
      ),
    ),
  );
}
