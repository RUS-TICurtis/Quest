import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_theme.dart';
import 'package:quest/features/interaction/connect/data/connect_tab_provider.dart';
import 'package:quest/features/interaction/connect/presentation/widgets/connect_connection_status.dart';
import 'package:quest/features/interaction/connect/presentation/widgets/connect_stories_sub_row.dart';
import 'package:quest/features/interaction/connect/presentation/widgets/connect_top_tab_bar.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/chat_folder_tab_bar.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chrome/telegram_chat_list_tile.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: ThemeData.dark(useMaterial3: true).copyWith(
      extensions: [AppTheme.darkColors],
    ),
    home: Scaffold(body: child),
  );
}

void main() {
  group('ConnectAppBarTitle connection state machine', () {
    testWidgets('renders idle title and live network/sync statuses', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const ConnectAppBarTitle(
            idleTitle: 'Chats',
            status: ConnectSyncStatus.connected,
          ),
        ),
      );
      expect(find.text('Chats'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      await tester.pumpWidget(
        _wrap(
          const ConnectAppBarTitle(
            idleTitle: 'Chats',
            status: ConnectSyncStatus.waitingForNetwork,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Waiting for network…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const ConnectAppBarTitle(
            idleTitle: 'Chats',
            status: ConnectSyncStatus.updating,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Updating…'), findsOneWidget);
    });
  });

  group('ChatFolderUnreadStats', () {
    test('counts unread chats per folder and detects unmuted vs muted badges', () {
      final threads = [
        ChatThread(
          id: 'dm_1',
          title: 'Ama',
          subtitle: 'Hey',
          time: '11:30',
          unread: 3,
          messages: const [],
          isMuted: false,
        ),
        ChatThread(
          id: 'grp_1',
          title: 'Accra Runners',
          subtitle: 'Run at 6am',
          time: '11:20',
          unread: 5,
          messages: const [],
          isGroup: true,
          isMuted: true,
        ),
      ];

      final allStats = ChatFolderUnreadStats.compute(ChatFolder.all, threads);
      expect(allStats.unreadChats, 2);
      expect(allStats.hasUnmutedUnread, isTrue);

      final groupStats =
          ChatFolderUnreadStats.compute(ChatFolder.groups, threads);
      expect(groupStats.unreadChats, 1);
      expect(groupStats.hasUnmutedUnread, isFalse);
    });
  });

  group('TelegramChatListTile priority subtitle & receipts', () {
    testWidgets('prioritizes typing over Draft over lastMessage and renders checkCheck', (
      tester,
    ) async {
      final thread = ChatThread(
        id: 't_1',
        title: 'Kwame',
        subtitle: 'See you there',
        time: '11:28',
        draftText: 'Almost ready',
        unread: 2,
        messages: [
          ChatMessage(
            id: 'm1',
            text: 'See you there',
            isMe: true,
            time: '11:28',
            status: MessageStatus.read,
          ),
        ],
      );

      // 1. Typing overrides Draft
      await tester.pumpWidget(
        _wrap(
          TelegramChatListTile(
            thread: thread,
            isTyping: true,
            onTap: () {},
            onLongPress: () {},
          ),
        ),
      );
      expect(find.text('typing'), findsOneWidget);
      expect(find.byIcon(LucideIcons.checkCheck), findsOneWidget);

      // 2. When not typing, Draft overrides lastMessage
      await tester.pumpWidget(
        _wrap(
          TelegramChatListTile(
            thread: thread,
            isTyping: false,
            onTap: () {},
            onLongPress: () {},
          ),
        ),
      );
      await tester.pump();
      expect(find.text('typing…'), findsNothing);
      expect(find.textContaining('Draft: Almost ready', findRichText: true), findsOneWidget);
    });
  });

  group('ConnectTopTabBar', () {
    testWidgets('renders all 4 text-only tabs + right Search icon and fires callbacks', (
      tester,
    ) async {
      int? selected;
      var searchTapped = false;
      await tester.pumpWidget(
        _wrap(
          ConnectTopTabBar(
            activeIndex: 0,
            onSelect: (i) => selected = i,
            onSearchTap: () => searchTapped = true,
          ),
        ),
      );

      expect(find.text('Chats'), findsOneWidget);
      expect(find.text('Guilds'), findsOneWidget);
      expect(find.text('Events'), findsOneWidget);
      expect(find.text('Radar'), findsOneWidget);
      expect(find.byIcon(LucideIcons.search), findsOneWidget);
      // Only the Search icon should be present (no icons on the 4 tabs).
      expect(find.byType(Icon), findsOneWidget);

      await tester.tap(find.text('Radar'));
      expect(selected, ConnectPillar.radar.index);

      await tester.tap(find.text('Guilds'));
      expect(selected, ConnectPillar.guilds.index);

      await tester.tap(find.byIcon(LucideIcons.search));
      expect(searchTapped, isTrue);
    });

    testWidgets('handles narrow 320px width and 1.5x text scale without overflow', (
      tester,
    ) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(1.5),
          ),
          child: _wrap(
            SizedBox(
              width: 320,
              child: ConnectTopTabBar(
                activeIndex: 1,
                onSelect: (_) {},
                onSearchTap: () {},
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byIcon(LucideIcons.search), findsOneWidget);
    });

    test('ConnectPillar.resolveRouteTab maps route params accurately', () {
      expect(ConnectPillar.resolveRouteTab('chats'), 0);
      expect(ConnectPillar.resolveRouteTab('guilds'), 1);
      expect(ConnectPillar.resolveRouteTab('communities'), 1);
      expect(ConnectPillar.resolveRouteTab('events'), 2);
      expect(ConnectPillar.resolveRouteTab('radar'), 3);
      expect(ConnectPillar.resolveRouteTab(null), 0);
    });

    test('ConnectActiveTabNotifier.step loops seamlessly across all 4 pillars', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(connectActiveTabProvider.notifier);
      expect(container.read(connectActiveTabProvider), 0);

      // Stepping backward from Chats (0) wraps to Radar (3).
      notifier.step(-1);
      expect(container.read(connectActiveTabProvider), 3);

      // Stepping forward from Radar (3) wraps to Chats (0).
      notifier.step(1);
      expect(container.read(connectActiveTabProvider), 0);
    });
  });

  group('ConnectStoriesSubRow', () {
    testWidgets('shows syncing indicator when updating, hides on offline/connected', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: _wrap(
            ConnectStoriesSubRow(
              visible: true,
              syncStatus: ConnectSyncStatus.updating,
              onExpandStories: () {},
            ),
          ),
        ),
      );
      expect(find.text('Updating…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.pumpWidget(
        ProviderScope(
          child: _wrap(
            ConnectStoriesSubRow(
              visible: true,
              syncStatus: ConnectSyncStatus.waitingForNetwork,
              onExpandStories: () {},
            ),
          ),
        ),
      );
      expect(find.text('Updating…'), findsNothing);
      expect(find.text('Syncing…'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      await tester.pumpWidget(
        ProviderScope(
          child: _wrap(
            ConnectStoriesSubRow(
              visible: false,
              syncStatus: ConnectSyncStatus.updating,
              onExpandStories: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Updating…'), findsNothing);
    });
  });
}
