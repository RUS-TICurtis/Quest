# Future Plan: Onboarding, Security & Search

## 1. Passkeys & Two-Step Verification (2FA PIN)
- **6-Digit Two-Step Verification PIN**: Optional app-level PIN lock / 2FA prompt during onboarding or in Security Settings.
- **Biometric / Passkey Unlock**: Local biometric gate for sensitive chats or app launch.

## 2. Media-Type Search Filter Chips
- **Pinned Search Filter Chips**: Add filter chips (`Unread`, `Photos`, `Videos`, `Links`, `GIFs`, `Audio`, `Documents`) directly under the Chats search bar, backed by Drift FTS5 (`chat_messages_fts`) and `chat_messages.type`.

## 3. Story Insights & Cache Maintenance
- **"Viewed By" Insights Bottom Sheet**: Draggable drawer inside the full-screen story viewer showing viewer profiles and exact view timestamps, plus direct Delete / Forward footer actions.
- **Bounded Story Cache**: Already implemented via `StoryStorageManager` (`36h` stalePeriod, `120` object cap, `24h` temp-export sweep).
