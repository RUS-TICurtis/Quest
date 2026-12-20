# Future Plan: Voice Notes, Video Notes & Calling

## 1. Voice Note Speech-to-Text (`→A`)
- **In-Bubble Transcription**: Reuse Quest's Gemini multimodal transcription pipeline (`.m4a` `inlineData`) to render a collapsible transcript directly inside `VoiceNoteBubble` on tap.

## 2. Waveform Trim Handles (Locked Recording Mode)
- **Pre-Send Audio Trimming**: When recording is locked, expose start/end trim handles on the amplitude waveform before tapping Send.

## 3. Proximity Sensor Earpiece Switching
- **Automatic Earpiece Routing**: On mobile, switch voice note playback from speaker to earpiece when the proximity sensor detects the phone is held to the ear.

## 4. Group Voice Chats & Livestreams
- **Scalable Audio Rooms**: Extend Agora calling to support large group voice chats / livestreams with raised-hand speaker queues and listener counts.
- **Call Links & Screen Sharing**: Shareable join links for group calls (up to 32 participants) with audio-enabled screen sharing.
