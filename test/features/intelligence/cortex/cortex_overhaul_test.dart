import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_theme.dart';
import 'package:quest/features/intelligence/cortex/presentation/widgets/cortex_history_sheet.dart';
import 'package:quest/features/intelligence/cortex/presentation/widgets/cortex_typing_bubble.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: ThemeData.dark(useMaterial3: true).copyWith(
      extensions: [AppTheme.darkColors],
    ),
    home: Scaffold(body: child),
  );
}

void main() {
  group('CortexTypingBubble', () {
    testWidgets('renders animated sparkle typing indicator cleanly', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(const CortexTypingBubble()));
      expect(find.byIcon(LucideIcons.sparkles), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(CortexTypingBubble), findsOneWidget);
    });
  });

  group('CortexHistorySheet', () {
    testWidgets('renders empty state and triggers New Chat callback', (
      tester,
    ) async {
      var newChatTapped = false;

      await tester.pumpWidget(
        _wrap(
          CortexHistorySheet(
            sessions: const [],
            onStartNewChat: () => newChatTapped = true,
            onSelectSession: (_) {},
            onDeleteSession: (_) {},
          ),
        ),
      );

      expect(find.text('Cortex History'), findsOneWidget);
      expect(find.text('No archived Cortex chats yet'), findsOneWidget);

      await tester.tap(find.text('New Chat'));
      expect(newChatTapped, isTrue);
    });

    testWidgets('lists archived sessions and wires resume & delete actions', (
      tester,
    ) async {
      String? resumedId;
      String? deletedId;

      final sessions = [
        const CortexSessionSummary(
          sessionId: 'ai_coach_hist_1001',
          title: 'Plan weekend hike in Aburi',
          preview: 'Here is a 3-step trail plan...',
          timeLabel: '2h ago',
          messageCount: 6,
        ),
        const CortexSessionSummary(
          sessionId: 'ai_coach_hist_1002',
          title: 'Voice note coaching',
          preview: 'Great cadence on your sprint...',
          timeLabel: 'Yesterday',
          messageCount: 4,
        ),
      ];

      await tester.pumpWidget(
        _wrap(
          CortexHistorySheet(
            sessions: sessions,
            onStartNewChat: () {},
            onSelectSession: (id) => resumedId = id,
            onDeleteSession: (id) => deletedId = id,
          ),
        ),
      );

      expect(find.text('Plan weekend hike in Aburi'), findsOneWidget);
      expect(find.text('Voice note coaching'), findsOneWidget);

      await tester.tap(find.text('Plan weekend hike in Aburi'));
      expect(resumedId, 'ai_coach_hist_1001');

      await tester.tap(find.byTooltip('Delete session').last);
      expect(deletedId, 'ai_coach_hist_1002');
    });
  });
}
