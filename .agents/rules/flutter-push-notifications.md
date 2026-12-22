# Enforce Flutter Push Notifications Architecture

**CRITICAL INSTRUCTION FOR ALL AGENTS:**
Whenever working on push notifications, local notifications, FCM/APNs payloads, or notification lifecycle/routing, you **MUST** follow `flutter-push-notifications` (`.agents/skills/flutter-push-notifications/SKILL.md`).

## Mandatory Guardrails:
1. **Payload Contracts**: Explicitly distinguish `notification`-only, `data`-only (silent), and hybrid (`notification` + `data`) payloads; never rely on `notification`-only for interactive cold-start routing.
2. **Lifecycle Determinism**: Handle foreground (`onMessage`), background (`@pragma('vm:entry-point')` + `onMessageOpenedApp`), and terminated cold starts (`getInitialMessage()` / `getNotificationAppLaunchDetails()` after Riverpod, Drift, and router initialization).
3. **Grouping & Deduplication**: Define explicit `AndroidNotificationChannel`s, group threads via `groupKey` + summary (`setGroupSummary(true)`) on Android and `threadIdentifier` on iOS, and use deterministic `id` / `tag` values.
4. **Cleanup & Disposal**: Cancel notifications (and the parent Android group summary when the last item is cleared) when threads are read or retracted, cancel `StreamSubscription`s in `ref.onDispose(...)`, close Drift in `finally` inside background isolates, and run full cleanup (`cancelAll()`, `deleteToken()`, topic unsubscribes, Drift state clear) on sign-out.
