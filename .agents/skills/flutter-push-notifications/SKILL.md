---
name: flutter-push-notifications
description: Governs push notification architecture in Flutter, including app lifecycle states, payload types, platform grouping/nesting, Drift/Riverpod sync, and proper disposal/cancellation lifecycles.
---

# Flutter Push Notifications

## 1. Notification Payload Types & Routing

Always distinguish between the three payload patterns when designing backend contracts and client handlers:

- **Notification-Only (`notification` block)**: System-handled when backgrounded or terminated. Avoid for interactive features because custom payload parsing is limited on cold starts.
- **Data-Only / Silent (`data` block only)**: Always routed to the app's background handler (`@pragma('vm:entry-point')`) across all lifecycle states. Use for Drift database sync, badge updates, or rendering custom local notifications via `flutter_local_notifications`.
- **Hybrid (`notification` + `data`)**: System displays the banner automatically when backgrounded/terminated; `data` is delivered when the user taps the notification or when the app is in the foreground.

## 2. App Lifecycle State Matrix

Handle every push notification deterministically across all three Flutter lifecycle states:

| Lifecycle State | Delivery Hook | Required Agent Behavior |
|---|---|---|
| **Foreground** | `FirebaseMessaging.onMessage` | OS suppresses banners by default. Either update Riverpod state silently (if the user is already viewing that thread/screen) or trigger a foreground local notification / in-app banner. |
| **Background** | `onBackgroundMessage` + `onMessageOpenedApp` | Isolate runs headless—do not access UI or active Riverpod `WidgetRef`. Persist incoming data directly to Drift, then handle navigation in `onMessageOpenedApp` upon tap. |
| **Terminated (Cold Start)** | `getInitialMessage()` + `getNotificationAppLaunchDetails()` | Check initial launch payloads after Riverpod providers, Drift DB, and GoRouter/Navigator are initialized, then route cleanly without race conditions. |

## 3. Display, Grouping & Nesting Behavior

- **Android Notification Channels**: Explicitly define `AndroidNotificationChannel` instances with appropriate `Importance` (`max`/`high` for heads-up alerts, `low`/`min` for silent syncs). Never rely on the default fallback channel for user-facing alerts.
- **Grouping & Nesting (Threads/Conversations)**:
  - **Android**: Assign a shared `groupKey` (e.g., `chat_<threadId>`) to individual notifications and post a summary notification (`setGroupSummary(true)`) using `InboxStyleInformation` or `MessagingStyleInformation` so notifications stack cleanly instead of flooding the shade.
  - **iOS (APNs)**: Set `threadIdentifier` in `DarwinNotificationDetails` (and `thread-id` in the APNs payload) to group related notifications into expandable stacks.
- **Deduplication & Updating (`tag` / `id`)**: Pass deterministic notification IDs (e.g., `threadId.hashCode`) or Android `tag`s when updating an ongoing status or replacing stale alerts so duplicates do not pile up.
- **Action Buttons & Inline Reply**: Configure `AndroidNotificationAction` (with inputs for direct reply) and `DarwinNotificationCategory` actions. Ensure background action callbacks persist responses to Drift immediately without launching the UI.

## 4. Disposal, Cancellation & Cleanup Lifecycle

Never leave stale system notifications, orphaned stream subscriptions, or lingering device tokens active after state transitions:

- **System Tray Dismissal & Summary Cleanup**:
  - Call `flutterLocalNotificationsPlugin.cancel(id, tag: tag)` immediately when the user reads or opens the corresponding thread/item inside the app, or when a remote "retract/read" silent push arrives.
  - **Android Group Summary Orphan Rule**: When cancelling the last individual notification in a `groupKey`, explicitly cancel the parent summary notification ID as well—otherwise Android can leave an empty group summary card stuck in the notification shade.
  - Track user swipe-dismissals via `onDidReceiveNotificationResponse` / `DeleteIntent` (Android) if badge counts or local "seen" flags in Drift need synchronization.
- **Riverpod Stream & Listener Disposal**:
  - Register `StreamSubscription` instances (`onMessage`, `onMessageOpenedApp`, `onTokenRefresh`) inside a `keepAlive` Riverpod provider and cancel all subscriptions inside `ref.onDispose(...)` to prevent duplicate listeners on hot restart or provider invalidation.
  - Guard any async post-frame navigation or Drift write after an `await` with mounted/disposed checks (`if (!ref.mounted) return;`).
- **Background Isolate Teardown**:
  - Inside `@pragma('vm:entry-point')` background handlers, wrap Drift database access in a `try / finally` block and call `await db.close()` in `finally` so background SQLite connections are disposed cleanly before the isolate terminates.
- **Logout & Session Disposal**:
  - On sign-out, execute a deterministic cleanup sequence: call `flutterLocalNotificationsPlugin.cancelAll()`, delete/unregister the FCM token (`FirebaseMessaging.instance.deleteToken()`), unsubscribe from user-scoped topics, and clear notification-tracking state in Drift so a subsequent user never receives or sees the previous user's alerts.
