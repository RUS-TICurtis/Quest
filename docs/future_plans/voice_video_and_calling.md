# Future Plan: Voice Notes, Video Notes & Calling

## 1. Voice Note Speech-to-Text (`→A`)
- **In-Bubble Transcription**: Reuse Quest's Gemini multimodal transcription pipeline (`.m4a` `inlineData`) to render a collapsible transcript directly inside `VoiceNoteBubble` on tap.

## 2. Waveform Trim Handles (Locked Recording Mode)
- **Pre-Send Audio Trimming**: When recording is locked, expose start/end trim handles on the amplitude waveform before tapping Send.

## 3. Proximity Sensor Earpiece Switching
- **Automatic Earpiece Routing**: On mobile, switch voice note playback from speaker to earpiece when the proximity sensor detects the phone is held to the ear.

## 4. Group Voice Chats & Livestreams _(Shipped 2026-12-31 on LiveKit SFU)_
- **Scalable Audio Rooms**: Live Stages (`stage`), Telegram-style drop-in Group Voice/Video Calls (`group_call`), and persistent Community Voice Channels (`community_voice`) are live on LiveKit SFU with `stage_participants`, server-enforced moderation RPCs, raised-hand queues, and desktop screen sharing. See `docs/architecture/15_calling_architecture.md`.
