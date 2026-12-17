import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// A [PageView] that can also be dragged with a mouse, trackpad or stylus
/// on desktop platforms (macOS/Windows).
///
/// The default [ScrollBehavior] on those platforms only reacts to touch-like
/// device kinds, so mouse drags would not flip pages. Wrapping the page view
/// in a [ScrollConfiguration] with a behavior whose `dragDevices` includes
/// touch/mouse/trackpad/stylus makes dragging work with every pointer.
class DraggablePageView extends StatelessWidget {
  final PageController controller;
  final List<Widget> children;

  const DraggablePageView({
    super.key,
    required this.controller,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return ScrollConfiguration(
      behavior: const _DesktopFriendlyScrollBehavior(),
      child: PageView(controller: controller, children: children),
    );
  }
}

/// Keeps Material overscroll/scrollbar decoration but accepts mouse,
/// trackpad, stylus and touch drags alike.
class _DesktopFriendlyScrollBehavior extends MaterialScrollBehavior {
  const _DesktopFriendlyScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };
}

/// Clickable page indicators below a [DraggablePageView], e.g.
/// `Akordy | Tekst | Notatki`. Tapping a label jumps to that page.
///
/// The highlighted tab always mirrors the visible card: while the controller
/// already reports a page it is read from there, and before the first layout
/// pass (when `controller.page` is not available yet) it falls back to the
/// controller's own [PageController.initialPage] — so opening a view that
/// lands on a non-zero page highlights the matching tab from the very first
/// frame. The initial offset is applied during layout via a non-notifying
/// `correctPixels`, so without this fallback the bar would keep highlighting
/// page 0 until the first user interaction.
class PageTabBar extends StatelessWidget {
  final PageController controller;
  final List<String> labels;
  final int pageCount;

  const PageTabBar({
    super.key,
    required this.controller,
    required this.labels,
    required this.pageCount,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final page = controller.hasClients && controller.position.haveDimensions
            ? controller.page!.round().clamp(0, pageCount - 1)
            : controller.initialPage;

        return Container(
          color: const Color(0xFF141414),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (var i = 0; i < pageCount; i++)
                // Each tab can shrink: with an increased iOS system text
                // size (Dynamic Type) the fixed 14 px labels grow and would
                // overflow the row. The Flexible lets a tab yield its
                // space, and the [FittedBox] then scales the label down to
                // fit (instead of the row spilling off the screen edge).
                Flexible(
                  child: TextButton(
                    onPressed: i == page
                        ? null
                        : () => controller.animateToPage(
                            i,
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeOut,
                          ),
                    style: TextButton.styleFrom(
                      foregroundColor: i == page
                          ? const Color(0xFFFFB74D)
                          : const Color(0xFFB0B0B0),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        i < labels.length ? labels[i] : '${i + 1}',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: i == page
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
