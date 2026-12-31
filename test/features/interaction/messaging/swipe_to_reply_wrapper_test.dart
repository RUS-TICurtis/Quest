import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quest/core/theme/app_theme.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/swipe_to_reply_wrapper.dart';

Widget _wrap(Widget child, {Size size = const Size(390, 844)}) {
  return MaterialApp(
    theme: ThemeData.dark(useMaterial3: true).copyWith(
      extensions: [AppTheme.darkColors],
    ),
    home: MediaQuery(
      data: MediaQueryData(size: size),
      child: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  group('SwipeToReplyWrapper', () {
    testWidgets('triggers onReply on interior right-swipe', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var replied = false;
      await tester.pumpWidget(
        _wrap(
          SwipeToReplyWrapper(
            onReply: () => replied = true,
            child: const SizedBox(width: 300, height: 60, child: Text('Hello')),
          ),
        ),
      );

      await tester.drag(find.text('Hello'), const Offset(90, 0));
      await tester.pumpAndSettle();
      expect(replied, isTrue);
    });

    testWidgets('ignores drags starting inside 24dp system edge zones', (
      tester,
    ) async {
      var replied = false;
      await tester.pumpWidget(
        _wrap(
          SwipeToReplyWrapper(
            onReply: () => replied = true,
            child: const SizedBox(width: 390, height: 60, child: Text('Edge')),
          ),
        ),
      );

      // Starts at x=10 (< 24dp left edge back-swipe zone)
      await tester.dragFrom(const Offset(10, 422), const Offset(100, 0));
      await tester.pumpAndSettle();
      expect(replied, isFalse);
    });

    testWidgets('disables horizontal swipe on desktop (>= 768px)', (
      tester,
    ) async {
      var replied = false;
      await tester.pumpWidget(
        _wrap(
          SwipeToReplyWrapper(
            onReply: () => replied = true,
            child: const SizedBox(width: 300, height: 60, child: Text('Desk')),
          ),
          size: const Size(1024, 768),
        ),
      );

      await tester.dragFrom(const Offset(400, 384), const Offset(90, 0));
      await tester.pumpAndSettle();
      expect(replied, isFalse);
    });
  });
}
