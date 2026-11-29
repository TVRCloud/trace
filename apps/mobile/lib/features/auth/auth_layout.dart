import 'package:flutter/material.dart';

import '../../core/auth/auth_look.dart';
import '../../theme/tokens.dart';
import 'auth_backdrop.dart';
import 'auth_visual.dart';
import 'auth_widgets.dart';

/// The frame of every auth screen, in the look the `auth_look` app control picks. Each look is one design, never mixed:
/// - dark: graphite ground with glows and a dot grid, the form straight on it, the main button pinned above the
///   keyboard;
/// - sheet: the spend-card picture on top, a sheet joined to the bottom edge (rounded top corners, grab handle) holding
///   the title, fields and buttons.
/// Both scroll when the keyboard or a big font leaves too little room.
class AuthLayout extends StatelessWidget {
  const AuthLayout({super.key, required this.topBar, required this.actions, required this.children});
  final Widget topBar;
  final Widget actions;

  /// Title, message and fields.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final look = AuthLookScope.of(context);
    return look == AuthLook.dark ? _dark(context) : _sheet(context);
  }

  Widget _dark(BuildContext context) {
    const gutter = EdgeInsets.symmetric(horizontal: AppSpace.gutter + 4);
    return Stack(
      fit: StackFit.expand,
      children: [
        const AuthBackdrop(),
        Scaffold(
          backgroundColor: Colors.transparent,
          resizeToAvoidBottomInset: true,
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: gutter,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: AppLayout.sheetMaxWidth),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [topBar, ...children]),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: gutter.copyWith(top: AppSpace.m, bottom: AppSpace.m),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: AppLayout.sheetMaxWidth),
                      child: actions,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _sheet(BuildContext context) {
    final c = context.colors;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    return Scaffold(
      backgroundColor: c.bg,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Column(
                children: [
                  Padding(padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter), child: topBar),
                  // The picture takes the room that is left and shrinks to it; it never has less than a little.
                  const Expanded(child: AuthVisual()),
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      color: c.card,
                      shape: ContinuousRectangleBorder(
                        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl * 2)),
                      ),
                    ),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(AppSpace.gutter + 4, AppSpace.m, AppSpace.gutter + 4, AppSpace.m + bottomInset),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: AppLayout.sheetMaxWidth),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Center(
                                child: Container(
                                  width: 36,
                                  height: 4,
                                  margin: const EdgeInsets.only(bottom: AppSpace.m),
                                  decoration: BoxDecoration(color: c.card2, borderRadius: BorderRadius.circular(2)),
                                ),
                              ),
                              ...children,
                              const SizedBox(height: AppSpace.m),
                              actions,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
