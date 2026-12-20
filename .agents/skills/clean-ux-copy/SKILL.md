---
name: clean-ux-copy
description: Enforces crisp, human, WhatsApp/Telegram-grade UI microcopy across Quest and bans backend vendor names, technical jargon, protocol terms, and verbose button explanations.
---

# Clean UX Copy Skill (Zero Technical Leakage)

Use this skill for all user-facing strings (`Text`, `SnackBar`, `AlertDialog`, `hintText`, `labelText`, `tooltip`, and empty states) in Quest's Flutter codebase.

## 1. Zero Technical & Infrastructure Leakage (Strict Ban List)

Never expose internal architecture, infrastructure providers, or technical mechanisms in user-facing UI copy:

- **Ban Service Provider & Vendor Names**: Never mention backend/cloud providers or SDKs in the UI (e.g., never write `"Uploading to Supabase..."`, `"Syncing via Firebase..."`, `"Mux"`, `"Cloudinary"`, `"Hive"`, `"Drift"`, `"SQLite"`, `"WebSockets"`). Use human outcomes instead: `"Sending..."`, `"Updating..."`, `"Saved"`.
- **Ban Protocol & Engineering Terms**: Never use words like `payload`, `cache`, `cached`, `blob`, `endpoint`, `latency`, `sync state`, `database`, `local storage`, `JWT`, `token`, `encryption key`, `chunk`, `bucket`, `isolate`, `render`, or `API` in user-facing text.
- **Ban Internal Data-Model Labels**: Never expose raw enum names or database fields (`container_type`, `is_public`, `uploading_state`). Translate them into natural everyday words (`Group`, `Channel`, `Public`, `Sending`).

## 2. Action-First, Self-Explanatory Buttons & Controls

- **Trust Standard Icons & Short Labels**: Keep button labels to **1 to 3 words max** (`Send`, `Save`, `Create Group`, `Mute`, `Join`, `Reply`, `Delete`).
- **No Redundant Button Explanations**: Never add sub-labels or helper sentences explaining what an obvious button does (e.g., do NOT write `"Tap 'Send' to dispatch your message"` or `"Click the camera icon to capture a photo"`).
- **No Redundant Icon + Text Duplication**: If a button already has an unambiguous icon in a standard slot (Send arrow, Back chevron, Search magnifying glass), do not pair it with a verbose sentence.

## 3. Concise, Natural Messaging Microcopy (WhatsApp / Telegram Tone)

- **Loading & Network States**: Keep status indicators ultra-brief (1–3 words):
  - Good: `Connecting...`, `Waiting for network...`, `Updating...`, `Sending...`
  - Bad: `Establishing secure socket connection to server...` or `Fetching latest message payloads from cloud database...`
- **Empty States & Onboarding**: Limit empty-state copy to **1 short headline (3–5 words)** and **1 optional single-sentence prompt**—never multi-paragraph feature essays.
  - Good: `"No messages yet"` / `"Send a message to start the conversation."`
  - Bad: `"This chat room currently contains zero cached messages in your local database..."`
- **Errors & Permissions**: State what went wrong and the single next action in plain everyday language without error codes or stack jargon.
  - Good: `"Couldn't send photo. Tap to retry."` / `"Allow camera access to take photos."`
  - Bad: `"HTTP 500 upload failed to storage bucket"` or `"Storage Access Framework URI permission denied."`

## 4. Codebase Copy Audit Checklist

1. Scan `lib/` UI widgets for `Supabase`, `Firebase`, `Cloudinary`, `Mux`, `Hive`, `Drift`, `SQLite`, `cache`, `cached`, `payload`, `bucket`, `database`, `endpoint`, `JWT`, `token`, `socket`, `API`.
2. Replace any technical or verbose strings with concise, natural WhatsApp/Telegram-style microcopy.
3. Verify with `flutter analyze` (zero errors, zero warnings).
