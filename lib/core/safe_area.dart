import 'dart:async';
import 'dart:js_interop';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

/// Tells Flutter about the notch and the home indicator. Flutter web always
/// reports zero safe areas, which put the bottom bar under the iPhone home
/// indicator, where iOS holds back or swallows taps.
class WebSafeArea extends StatefulWidget {
  const WebSafeArea({super.key, required this.child});
  final Widget child;

  @override
  State<WebSafeArea> createState() => _WebSafeAreaState();
}

class _WebSafeAreaState extends State<WebSafeArea> {
  late final web.HTMLElement _probe;
  late final JSFunction _onResize = ((web.Event _) => _read()).toJS;
  final _timers = <Timer>[];
  EdgeInsets _insets = EdgeInsets.zero;

  @override
  void initState() {
    super.initState();
    _probe = web.document.createElement('div') as web.HTMLElement
      ..id = 'safe-area-probe'
      ..style.cssText =
          'position:fixed;visibility:hidden;pointer-events:none;'
          'padding:env(safe-area-inset-top) env(safe-area-inset-right) '
          'env(safe-area-inset-bottom) env(safe-area-inset-left)';
    web.document.body!.append(_probe);
    _insets = _measure();
    web.window.addEventListener('resize', _onResize);
    // iOS can settle the insets a moment after launch.
    for (final ms in const [300, 1500]) {
      _timers.add(Timer(Duration(milliseconds: ms), _read));
    }
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    web.window.removeEventListener('resize', _onResize);
    _probe.remove();
    super.dispose();
  }

  void _read() {
    final next = _measure();
    if (mounted && next != _insets) setState(() => _insets = next);
  }

  EdgeInsets _measure() {
    final s = web.window.getComputedStyle(_probe);
    double px(String v) => double.tryParse(v.replaceAll('px', '')) ?? 0;
    final e = EdgeInsets.fromLTRB(
      px(s.paddingLeft),
      px(s.paddingTop),
      px(s.paddingRight),
      px(s.paddingBottom),
    );
    return e.bottom == 0 && _coversHomeIndicator() ? e.copyWith(bottom: 34) : e;
  }

  /// Home Screen apps can report no inset although the page runs to the bottom
  /// of an iPhone that has a home indicator (screens of 812pt and taller).
  bool _coversHomeIndicator() {
    final w = web.window;
    final h = w.screen.height;
    return w.navigator.userAgent.contains('iPhone') &&
        w.matchMedia('(display-mode: standalone)').matches &&
        w.matchMedia('(orientation: portrait)').matches &&
        h >= 812 &&
        // At most the status bar is missing from the page height.
        h - web.document.documentElement!.clientHeight < 70;
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return MediaQuery(
      data: mq.copyWith(
        viewPadding: _insets,
        // The keyboard covers the home indicator.
        padding: _insets.copyWith(
          bottom: max(0, _insets.bottom - mq.viewInsets.bottom),
        ),
      ),
      child: widget.child,
    );
  }
}
