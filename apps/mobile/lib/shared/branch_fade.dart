import 'package:flutter/widgets.dart';

import 'motion.dart';

/// The tab pages, all kept alive like an `IndexedStack` (scroll positions and drafts survive a switch), with a short
/// fade-in on the page that becomes current. Opacity only: nothing moves, so no layout shifts. The first build and
/// the system "remove animations" setting show the page at once. Hidden tabs take no focus.
class BranchFade extends StatefulWidget {
  const BranchFade({super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;

  @override
  State<BranchFade> createState() => _BranchFadeState();
}

class _BranchFadeState extends State<BranchFade> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.fast, value: 1);
  late final Animation<double> _opacity = CurvedAnimation(parent: _c, curve: Motion.out);

  @override
  void didUpdateWidget(BranchFade old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    if (Motion.reduced(context)) {
      _c.value = 1;
    } else {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: IndexedStack(
        index: widget.index,
        children: [
          for (var i = 0; i < widget.children.length; i++)
            Offstage(
              offstage: i != widget.index,
              child: ExcludeFocus(
                excluding: i != widget.index,
                child: TickerMode(enabled: i == widget.index, child: widget.children[i]),
              ),
            ),
        ],
      ),
    );
  }
}
