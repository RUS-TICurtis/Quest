import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_theme.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/media/telegram_media_gallery_viewer.dart';

void main() {
  group('TelegramMediaGalleryViewer', () {
    testWidgets('displays multi-item counter, caption, and reply/forward tools', (
      tester,
    ) async {
      final items = const [
        SharedMediaEntry(
          id: 'm1',
          url: 'https://example.com/1.jpg',
          caption: 'First sunset',
          senderName: 'Ama',
          timestampLabel: '14:20',
        ),
        SharedMediaEntry(
          id: 'm2',
          url: 'https://example.com/2.mp4',
          isVideo: true,
          caption: 'Second clip',
          senderName: 'Kojo',
          timestampLabel: '14:25',
        ),
      ];

      var forwardedId = '';
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: ThemeData.dark(useMaterial3: true).copyWith(
              extensions: [AppTheme.darkColors],
            ),
            home: TelegramMediaGalleryViewer(
              items: items,
              initialIndex: 0,
              onForward: (entry) => forwardedId = entry.id,
              onReply: (_, _) async {},
            ),
          ),
        ),
      );

      expect(find.text('1 of 2'), findsOneWidget);
      expect(find.text('First sunset'), findsOneWidget);
      expect(find.byIcon(LucideIcons.download), findsOneWidget);
      expect(find.byIcon(LucideIcons.forward), findsOneWidget);

      await tester.tap(find.byIcon(LucideIcons.forward));
      expect(forwardedId, 'm1');
    });
  });
}
