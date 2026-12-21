import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app_projekt/features/network/presentation/providers/network_providers.dart';
import 'package:app_projekt/features/settings/data/providers/settings_providers.dart';
import 'package:app_projekt/features/song_viewer/presentation/providers/font_size_provider.dart';
import 'package:app_projekt/features/song_viewer/presentation/widgets/vocalist_slides_view.dart';

/// Fixture song: three slides so previous/next, the boundary guards and
/// the slide counter can all be observed.
const List<String> _slides = ['Zwrotka jedna', 'Zwrotka dwa', 'Zwrotka trzy'];
const String _songId = 'song-1';

String _counterAt(int slideIndex) =>
    'Slajd ${slideIndex + 1} / ${_slides.length}';

/// The touch-zone geometry on the default 800x600 test surface: the five
/// zones split the screen vertically as 1/4 | 1/2 | 1/4, the bands in half
/// horizontally.
const Offset _topLeftZone = Offset(200, 75);
const Offset _topRightZone = Offset(600, 75);
const Offset _middleLeftZone = Offset(200, 300);
const Offset _middleRightZone = Offset(600, 300);
const Offset _bottomZone = Offset(400, 525);

/// A fling far above the 200 px/s swipe threshold: a definite slide swipe.
const Offset _swipeOffset = Offset(-300, 0);
const double _swipeSpeed = 800;

/// A release far below the threshold: a finger micro-jitter that must not
/// switch slides.
const Offset _jitterOffset = Offset(-120, 0);
const double _jitterSpeed = 100;

/// Master notifier double: pretends the local device hosts a running master
/// server and records every live slide pushed to the clients, so the tests
/// can prove that a swipe relays the same live sync as a zone tap.
class _RecordingMasterServerNotifier extends MasterServerNotifier {
  final List<(String, int)> publishedSlides = [];

  @override
  Future<MasterServerStatus> build() async =>
      const MasterServerStatus(isRunning: true);

  @override
  void publishLiveSlide(String songId, int slideIndex) {
    publishedSlides.add((songId, slideIndex));
  }
}

/// Deterministic AUTO font mode: the slide text fits the test surface with
/// room to spare, so the slide content is never scrollable.
class _AutoFontSizeModeNotifier extends SongFontSizeModeNotifier {
  @override
  Future<SongFontSizeMode> build() async => SongFontSizeMode.auto;
}

/// Stage edit lock off, so the middle-zone long press opens the editor
/// route instead of the "Edycja zablokowana" snackbar.
class _StageEditLockOffNotifier extends StageEditLockNotifier {
  @override
  Future<bool> build() async => false;
}

/// Pumps the vocalist slides view for the fixture song on top of a
/// minimal songbook route, with the master/font/lock providers replaced by
/// deterministic test doubles. [slides] overrides the fixture slides (used
/// by the AUTO-fit geometry tests). Returns the master double so the tests
/// can inspect the live slide publishes.
Future<_RecordingMasterServerNotifier> _pumpViewer(
  WidgetTester tester, {
  List<String>? slides,
}) async {
  final masterNotifier = _RecordingMasterServerNotifier();
  final fontSizeNotifier = _AutoFontSizeModeNotifier();
  final stageLockNotifier = _StageEditLockOffNotifier();
  final router = GoRouter(
    initialLocation: '/home',
    routes: [
      GoRoute(
        path: '/home',
        builder: (context, state) =>
            const Scaffold(body: Center(child: Text('Śpiewnik testowy'))),
      ),
      GoRoute(
        path: '/song-viewer/:songId',
        builder: (context, state) => VocalistSlidesView(
          slides: slides ?? _slides,
          songId: state.pathParameters['songId']!,
        ),
      ),
      GoRoute(
        path: '/song/:id/edit',
        builder: (context, state) =>
            const Scaffold(body: Center(child: Text('EDYTOR UTWORU'))),
      ),
    ],
  );

  final container = ProviderContainer(
    overrides: [
      masterServerProvider.overrideWith(() => masterNotifier),
      songFontSizeModeProvider.overrideWith(() => fontSizeNotifier),
      stageEditLockProvider.overrideWith(() => stageLockNotifier),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
        routerConfig: router,
      ),
    ),
  );
  // In the app main.dart listens to the master provider from startup, so
  // it is already built by the first gesture; mirror that here, otherwise
  // the very first read sees AsyncLoading and skips the live publish.
  await container.read(masterServerProvider.future);
  router.push('/song-viewer/$_songId');
  await tester.pumpAndSettle();
  return masterNotifier;
}

/// A fast left swipe (next slide), starting from the middle-right zone so
/// the gesture is proven to work exactly where the zone taps live.
Future<void> _swipeLeft(WidgetTester tester) =>
    tester.flingFrom(_middleRightZone, _swipeOffset, _swipeSpeed);

/// A fast right swipe (previous slide), starting from the middle-left zone.
Future<void> _swipeRight(WidgetTester tester) =>
    tester.flingFrom(_middleLeftZone, const Offset(300, 0), _swipeSpeed);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('VocalistSlidesView slide swipes', () {
    testWidgets('a left swipe goes to the next slide and relays the live '
        'slide to the master clients', (tester) async {
      final master = await _pumpViewer(tester);
      expect(find.text(_counterAt(0)), findsOneWidget);

      await _swipeLeft(tester);
      await tester.pumpAndSettle();
      expect(find.text(_counterAt(1)), findsOneWidget);
      expect(find.text(_slides[1]), findsOneWidget);

      await _swipeLeft(tester);
      await tester.pumpAndSettle();
      expect(find.text(_counterAt(2)), findsOneWidget);
      expect(find.text(_slides[2]), findsOneWidget);

      // The swipe relayed the same live sync as a middle-zone tap would.
      expect(master.publishedSlides, [(_songId, 1), (_songId, 2)]);
    });

    testWidgets('a right swipe goes back to the previous slide', (
      tester,
    ) async {
      final master = await _pumpViewer(tester);
      await _swipeLeft(tester);
      await tester.pumpAndSettle();
      await _swipeLeft(tester);
      await tester.pumpAndSettle();
      expect(find.text(_counterAt(2)), findsOneWidget);
      master.publishedSlides.clear();

      await _swipeRight(tester);
      await tester.pumpAndSettle();
      expect(find.text(_counterAt(1)), findsOneWidget);

      await _swipeRight(tester);
      await tester.pumpAndSettle();
      expect(find.text(_counterAt(0)), findsOneWidget);
      expect(master.publishedSlides, [(_songId, 1), (_songId, 0)]);

      // At the first slide a further right swipe is a no-op.
      await _swipeRight(tester);
      await tester.pumpAndSettle();
      expect(find.text(_counterAt(0)), findsOneWidget);
      expect(master.publishedSlides, [(_songId, 1), (_songId, 0)]);
    });

    testWidgets('a slow horizontal release (below the velocity threshold) '
        'does not switch slides', (tester) async {
      final master = await _pumpViewer(tester);

      await tester.fling(
        find.byType(VocalistSlidesView),
        _jitterOffset,
        _jitterSpeed,
      );
      await tester.pumpAndSettle();

      expect(find.text(_counterAt(0)), findsOneWidget);
      expect(find.text(_slides[0]), findsOneWidget);
      expect(master.publishedSlides, isEmpty);
    });

    testWidgets('a swipe while the blackout is on does not switch slides '
        'in the background', (tester) async {
      final master = await _pumpViewer(tester);

      // Blackout on: the slide content disappears entirely.
      await tester.tapAt(_bottomZone);
      await tester.pumpAndSettle();
      expect(find.text(_slides[0]), findsNothing);
      expect(find.text(_counterAt(0)), findsNothing);

      // Swipes hit the two blackout halves, which keep their tap behavior.
      await _swipeLeft(tester);
      await tester.pumpAndSettle();
      expect(master.publishedSlides, isEmpty);
      expect(find.text(_counterAt(0)), findsNothing);

      // Restoring the song (right blackout half) shows the SAME slide.
      await tester.tapAt(const Offset(600, 300));
      await tester.pumpAndSettle();
      expect(find.text(_counterAt(0)), findsOneWidget);
      expect(find.text(_slides[0]), findsOneWidget);
    });
  });

  group('VocalistSlidesView touch zones alongside the swipe gesture', () {
    testWidgets('tap on the top-left zone goes back to the songbook', (
      tester,
    ) async {
      await _pumpViewer(tester);
      expect(find.text('Śpiewnik testowy'), findsNothing);

      await tester.tapAt(_topLeftZone);
      await tester.pumpAndSettle();

      expect(find.text('Śpiewnik testowy'), findsOneWidget);
      expect(find.text(_counterAt(0)), findsNothing);
    });

    testWidgets('tap on the top-right zone jumps to slide 1', (tester) async {
      await _pumpViewer(tester);
      await _swipeLeft(tester);
      await tester.pumpAndSettle();
      await _swipeLeft(tester);
      await tester.pumpAndSettle();
      expect(find.text(_counterAt(2)), findsOneWidget);

      await tester.tapAt(_topRightZone);
      await tester.pumpAndSettle();

      expect(find.text(_counterAt(0)), findsOneWidget);
      expect(find.text(_slides[0]), findsOneWidget);
    });

    testWidgets('taps on the middle zones still navigate previous/next', (
      tester,
    ) async {
      final master = await _pumpViewer(tester);

      await tester.tapAt(_middleRightZone);
      await tester.pumpAndSettle();
      expect(find.text(_counterAt(1)), findsOneWidget);

      await tester.tapAt(_middleLeftZone);
      await tester.pumpAndSettle();
      expect(find.text(_counterAt(0)), findsOneWidget);

      // Boundary: previous at the first slide is a no-op.
      await tester.tapAt(_middleLeftZone);
      await tester.pumpAndSettle();
      expect(find.text(_counterAt(0)), findsOneWidget);

      await tester.tapAt(_middleRightZone);
      await tester.pumpAndSettle();
      await tester.tapAt(_middleRightZone);
      await tester.pumpAndSettle();
      expect(find.text(_counterAt(2)), findsOneWidget);

      // Boundary: next at the last slide is a no-op.
      await tester.tapAt(_middleRightZone);
      await tester.pumpAndSettle();
      expect(find.text(_counterAt(2)), findsOneWidget);

      expect(master.publishedSlides, [
        (_songId, 1),
        (_songId, 0),
        (_songId, 1),
        (_songId, 2),
      ]);
    });

    testWidgets('long press on a middle zone opens the editor', (tester) async {
      await _pumpViewer(tester);

      await tester.longPressAt(_middleLeftZone);
      await tester.pumpAndSettle();
      expect(find.text('EDYTOR UTWORU'), findsOneWidget);

      // Back to the slides view; the right middle zone long-presses too.
      await _pumpViewer(tester);
      await tester.longPressAt(_middleRightZone);
      await tester.pumpAndSettle();
      expect(find.text('EDYTOR UTWORU'), findsOneWidget);
    });

    testWidgets('tap on the bottom zone enables the black screen and the '
        'right blackout half restores the song', (tester) async {
      await _pumpViewer(tester);

      await tester.tapAt(_bottomZone);
      await tester.pumpAndSettle();
      expect(find.text(_slides[0]), findsNothing);
      expect(find.text(_counterAt(0)), findsNothing);

      await tester.tapAt(const Offset(600, 300));
      await tester.pumpAndSettle();
      expect(find.text(_slides[0]), findsOneWidget);
      expect(find.text(_counterAt(0)), findsOneWidget);
    });
  });

  group('VocalistSlidesView tablet layout (centering, full width, fullscreen)',
      () {
    /// Records every `SystemChrome.setEnabledSystemUIMode` call sent over the
    /// platform channel, so the tests can prove the view enters immersive mode
    /// on init and restores edge-to-edge on dispose.
    final List<String> uiModeCalls = [];

    setUp(() {
      uiModeCalls.clear();
    });

    /// Installs a mock handler on the platform channel that records every
    /// `SystemChrome.setEnabledSystemUIMode` invocation (the argument is the
    /// mode's string form, e.g. `SystemUiMode.immersiveSticky`).
    void recordSystemUiModeCalls(WidgetTester tester) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
          uiModeCalls.add(call.arguments as String);
        }
        return null;
      });
    }

    testWidgets('the slide text is centered horizontally', (tester) async {
      await _pumpViewer(tester);

      final textWidget = tester.widget<Text>(find.text(_slides[0]));
      expect(
        textWidget.textAlign,
        TextAlign.center,
        reason: 'the Vocalist slide must be centered (read from a distance)',
      );

      // The block is wrapped in a Center, not pinned to an edge.
      expect(
        find.ancestor(of: find.text(_slides[0]), matching: find.byType(Center)),
        findsWidgets,
      );
    });

    testWidgets('the slide text spans the full screen width (minus small '
        'margins)', (tester) async {
      await _pumpViewer(tester);

      final screenLogicalWidth =
          tester.view.physicalSize.width / tester.view.devicePixelRatio;

      final renderBox =
          tester.renderObject(find.text(_slides[0])) as RenderBox;
      final textWidth = renderBox.size.width;

      // The slide content reserves only a 1 px horizontal padding on each
      // side (plus the 2 px AUTO sub-pixel slack); the text must therefore
      // span at least 85% of the screen width — a narrow ConstrainedBox or
      // maxWidth would shrink it far below that.
      expect(
        textWidth,
        greaterThanOrEqualTo(screenLogicalWidth * 0.85),
        reason: 'the slide text is only $textWidth px wide on a '
            '$screenLogicalWidth px screen — it does not use the full width',
      );

      // And it stays inside the screen (no overflow past either edge).
      final leftEdge = renderBox.localToGlobal(Offset.zero).dx;
      expect(leftEdge, greaterThanOrEqualTo(0));
      expect(leftEdge + textWidth, lessThanOrEqualTo(screenLogicalWidth));
    });

    testWidgets('entering the view hides the system bars (immersiveSticky) '
        'and leaving restores edge-to-edge', (tester) async {
      recordSystemUiModeCalls(tester);

      await _pumpViewer(tester);
      expect(
        uiModeCalls,
        contains('SystemUiMode.immersiveSticky'),
        reason: 'the Vocalist view must enter immersive mode on init',
      );

      // Leaving the view (popping back to the songbook) restores the standard
      // system bars.
      await tester.tapAt(_topLeftZone);
      await tester.pumpAndSettle();

      expect(
        uiModeCalls,
        contains('SystemUiMode.edgeToEdge'),
        reason: 'leaving the Vocalist view must restore edge-to-edge mode',
      );

      // The restore call comes after the immersive one.
      final immersiveIndex = uiModeCalls.indexOf('SystemUiMode.immersiveSticky');
      final restoreIndex = uiModeCalls.indexOf('SystemUiMode.edgeToEdge');
      expect(restoreIndex, greaterThan(immersiveIndex));
    });
  });

  group('VocalistSlidesView font-size control removal and projector scaling',
      () {
    testWidgets('the fullscreen slide view has no font-size (tT) control', (
      tester,
    ) async {
      await _pumpViewer(tester);

      // The font-size icon was moved to the vocalist notes screen so that no
      // control occupies the top of the projected slide. The slides view must
      // be free of it (and of any other format_size icon).
      expect(
        find.byIcon(Icons.format_size),
        findsNothing,
        reason: 'the slide view must not show the font-size (tT) control',
      );

      // The slide content and counter are still present.
      expect(find.text(_slides[0]), findsOneWidget);
      expect(find.text(_counterAt(0)), findsOneWidget);
    });

    testWidgets('at projector resolution (1024x768) the slide text scales '
        'large and stays within the screen', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await _pumpViewer(tester);

      final textWidget = tester.widget<Text>(find.text(_slides[0]));
      // The AUTO fit is no longer artificially capped near ~48-56 px on a
      // large surface: with the raised ceiling (300 px), tighter padding and
      // line height, a short verse grows to fill the projector screen.
      expect(
        textWidget.style?.fontSize,
        greaterThan(56),
        reason: 'the slide text should scale beyond the old ~48-56 px cap on a '
            'projector, but got ${textWidget.style?.fontSize}',
      );

      // And it stays inside the screen (no overflow past either edge).
      final renderBox = tester.renderObject(find.text(_slides[0])) as RenderBox;
      final leftEdge = renderBox.localToGlobal(Offset.zero).dx;
      final rightEdge = leftEdge + renderBox.size.width;
      expect(leftEdge, greaterThanOrEqualTo(0));
      expect(rightEdge, lessThanOrEqualTo(1024));
    });

    testWidgets('on a 1512x868 screen an 8-line slide fills the screen '
        'height — the hidden bottom reserve is gone', (tester) async {
      tester.view.physicalSize = const Size(1512, 868);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // Eight SHORT lines (longest 15 glyphs): at this line length the AUTO
      // fit is height-limited (the width limit would only cap the font
      // lower), so the block grows until it hits the full slide height.
      const String eightLineSlide = 'Wracaj do domu\n'
          'Gwiazdy gasną\n'
          'Noc się budzi\n'
          'Świat się kręci\n'
          'Zostań ze mną\n'
          'Nie gaś światła\n'
          'Ta noc trwa\n'
          'Jesteś tu';
      await _pumpViewer(tester, slides: [eightLineSlide]);

      final RenderBox renderBox =
          tester.renderObject(find.text(eightLineSlide)) as RenderBox;
      final double textHeight = renderBox.size.height;
      final Offset textTopLeft = renderBox.localToGlobal(Offset.zero);
      final double screenLogicalHeight =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      final double topMargin = textTopLeft.dy;
      final double bottomMargin =
          screenLogicalHeight - textTopLeft.dy - textHeight;

      // The old bottom reserve (the blackout band = a quarter of the screen,
      // ~217 px on an 868 px screen) capped an 8-line verse at ~642 px and
      // left ~113 px margins. With the full-height fit the block must
      // exceed 820 px.
      expect(
        textHeight,
        greaterThan(820),
        reason: 'the 8-line slide text is only $textHeight px tall on a '
            '1512x868 screen — a hidden height reserve still caps the AUTO '
            'fit',
      );

      // The block stays centered (outer Center): the top and bottom margins
      // collapse from ~113 px to the slide's 5 px padding plus the centering
      // remainder (measured: an 856 px block on an 868 px screen leaves 6 px
      // per side) — nowhere near the old quarter-screen reserve.
      expect(topMargin, greaterThanOrEqualTo(0));
      expect(bottomMargin, greaterThanOrEqualTo(0));
      expect(
        topMargin,
        lessThanOrEqualTo(20),
        reason: 'the top margin collapsed to $topMargin px (was ~113 px with '
            'the bottom reserve)',
      );
      expect(
        bottomMargin,
        lessThanOrEqualTo(20),
        reason: 'the bottom margin collapsed to $bottomMargin px (was ~113 px '
            'with the bottom reserve)',
      );
    });

    testWidgets('the slide text is pure white for maximum projector '
        'contrast', (tester) async {
      await _pumpViewer(tester);

      final textWidget = tester.widget<Text>(find.text(_slides[0]));
      expect(
        textWidget.style?.color,
        const Color(0xFFFFFFFF),
        reason: 'the projected slide text must be pure white (#FFFFFF)',
      );
    });
  });
}
