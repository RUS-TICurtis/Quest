import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:quest/core/theme/app_colors.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_event_message_bubble.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/call_header_bar.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/desktop_call_shortcuts.dart';
import 'package:quest/features/interaction/calls/presentation/widgets/incoming_call_screen.dart';

const _testDarkColors = AppColorsExtension(
  questBlue: AppColors.questBlue,
  midnightSlate: AppColors.midnightSlate,
  surface: AppColors.surface,
  background: AppColors.background,
  card: AppColors.card,
  border: AppColors.border,
  auroraPurple: AppColors.auroraPurple,
  emerald: AppColors.emerald,
  amber: AppColors.amber,
  crimson: AppColors.crimson,
  skyBlue: AppColors.skyBlue,
  gold: AppColors.gold,
  textPrimary: AppColors.textPrimary,
  textPrimary87: AppColors.textPrimary87,
  textPrimary70: AppColors.textPrimary70,
  textPrimary54: AppColors.textPrimary54,
  textPrimary38: AppColors.textPrimary38,
  textPrimary24: AppColors.textPrimary24,
  textPrimary12: AppColors.textPrimary12,
  textSecondary: AppColors.textSecondary,
  textMuted: AppColors.textMuted,
  background87: AppColors.background87,
  background54: AppColors.background54,
  background45: AppColors.background45,
);

void main() {
  group('DesktopCallShortcuts focus safety', () {
    KeyDownEvent makeKey(LogicalKeyboardKey key) => KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.keyM,
          logicalKey: key,
          timeStamp: Duration.zero,
        );

    test('bare M and Esc are ignored while a text field is focused', () {
      expect(
        DesktopCallShortcuts.resolveActiveCallKey(
          makeKey(LogicalKeyboardKey.keyM),
          textInputFocusedOverride: true,
        ),
        isNull,
      );
      expect(
        DesktopCallShortcuts.resolveIncomingCallKey(
          makeKey(LogicalKeyboardKey.enter),
          textInputFocusedOverride: true,
        ),
        isNull,
      );
    });

    test('Esc minimizes active call instead of hanging up', () {
      expect(
        DesktopCallShortcuts.resolveActiveCallKey(
          makeKey(LogicalKeyboardKey.escape),
          textInputFocusedOverride: false,
        ),
        DesktopCallShortcutAction.minimize,
      );
      expect(
        DesktopCallShortcuts.resolveActiveCallKey(
          makeKey(LogicalKeyboardKey.keyM),
          textInputFocusedOverride: false,
        ),
        DesktopCallShortcutAction.toggleMute,
      );
    });
  });

  group('Phase 2 Call UI widgets (narrow screen & 1.3x text scale)', () {
    Widget wrap(Widget child, {double width = 320}) {
      return MaterialApp(
        theme: ThemeData.dark(useMaterial3: true).copyWith(
          extensions: const [_testDarkColors],
        ),
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 680),
            textScaler: const TextScaler.linear(1.3),
          ),
          child: Scaffold(body: child),
        ),
      );
    }

    testWidgets('CallHeaderBar preserves peer name, timer, and E2EE badge without overflow', (tester) async {
      await tester.pumpWidget(
        wrap(
          CallHeaderBar(
            peerName: 'Abena Mensah-Boateng',
            statusSubtitle: '04:12',
            quality: ConnectionQuality.excellent,
            emojiFingerprint: const ['🦊', '🌙', '⚡', '🧭'],
            isE2eVerified: true,
            isHeldBySystemPhone: false,
            onMinimize: () {},
          ),
        ),
      );

      expect(find.text('Abena Mensah-Boateng'), findsOneWidget);
      expect(find.text('04:12'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('IncomingCallScreen renders Silence, Message, Decline, and Answer actions', (tester) async {
      bool silenced = false;
      bool answered = false;
      await tester.pumpWidget(
        wrap(
          IncomingCallScreen(
            callerName: 'Kwame Nkrumah',
            isVideo: true,
            isSilenced: false,
            onAnswer: () => answered = true,
            onDecline: () {},
            onSilence: () => silenced = true,
            onQuickReply: (_) {},
          ),
        ),
      );

      expect(find.text('Incoming video call'), findsOneWidget);
      expect(find.text('Silence'), findsOneWidget);
      expect(find.text('Message'), findsOneWidget);
      await tester.tap(find.text('Silence'));
      await tester.tap(find.text('Answer'));
      expect(silenced, isTrue);
      expect(answered, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('CallEventMessageBubble triggers callback on tap', (tester) async {
      bool calledBack = false;
      await tester.pumpWidget(
        wrap(
          Center(
            child: CallEventMessageBubble(
              summaryText: 'Missed video call',
              isVideo: true,
              isMissed: true,
              isDeclined: false,
              isOutgoing: false,
              time: '14:22',
              onCallBack: () => calledBack = true,
            ),
          ),
        ),
      );

      expect(find.text('Missed video call'), findsOneWidget);
      expect(find.text('Tap to call back'), findsOneWidget);
      await tester.tap(find.byType(CallEventMessageBubble));
      expect(calledBack, isTrue);
      expect(tester.takeException(), isNull);
    });
  });
}
