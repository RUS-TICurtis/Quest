_Last Modified: 2026-12-25_

# Emoji Asset Licensing, Emojipedia Policy & Fallback Strategy

## 1. Emojipedia Reference Policy

Emojipedia is used **strictly as a reference encyclopedia**, never as a CDN or asset host.

### Allowed Uses
- **Search keywords & aliases:** Improving keyword matching, slang, and meanings in `AppEmojiPicker`.
- **Codepoint & ZWJ debugging:** Verifying exact Unicode rune sequences when an emoji fails to resolve in `kFluent3DUnicodeToIndex` or `EmojiStyleResolver`.
- **Unicode release tracking:** Checking newly added Unicode emojis when regenerating bundled sprite sheets or animated packs.
- **Cross-platform visual QA:** Comparing how glyphs read across Apple, Android, Samsung, and Microsoft so meanings stay consistent.
- **Licensing verification:** Checking `/licensing` before adopting any new vendor pack.

### Prohibited Uses
- **No scraping or hotlinking** of Emojipedia-hosted images (violates Emojipedia ToS; Emojipedia does not own the underlying artwork copyrights).

---

## 2. Vendor Licensing Matrix

| Vendor | License | Safe for Commercial Bundling in Quest? | Role in Quest |
| :--- | :--- | :--- | :--- |
| **Microsoft (Fluent 3D)** | MIT | **Yes** | Primary style pack (target: bundled offline 72×72 WebP sprite sheet) |
| **Google (Noto Color / Noto Animated)** | OFL 1.1 / CC BY 4.0 | **Yes** | **Primary fallback** for missing/unavailable glyphs & `.tgs` animated reactions |
| **Twitter / X (Twemoji)** | CC BY 4.0 | **Yes** | Optional flat-vector alternative |
| **Tossface 3D** | Apache 2.0 | **Yes** | Optional on-demand CDN style pack |
| **JoyPixels** | Paid / attribution tiers | Only with a commercial license | Not used |
| **Apple, Samsung, Facebook, WhatsApp, Snapchat, TikTok** | Proprietary | **No** (App Store / Play Store copyright risk) | Banned |

---

## 3. Fallback Chain (Google Noto Over Native)

When rendering emojis in `ThemedEmoji` (and when executing the bundled Fluent 3D + Noto Animated plan):

1. **Primary Pack** — Selected `EmojiStylePack` (default: **Fluent 3D**).
2. **Primary Fallback: Google Noto (`googlefonts/noto-emoji` / `noto-emoji-animation`)** — Whenever a glyph is missing from the primary pack (e.g. unbundled skin-tone variant or ZWJ sequence) or fails to load, fall back to **Google Noto** instead of the OS native emoji font so visual styling remains consistent across Android, iOS, Windows, and Web.
   - Static PNG fallback URL pattern: `https://cdn.jsdelivr.net/gh/googlefonts/noto-emoji@main/png/128/emoji_u<hex_underscore>.png`
   - Animated `.tgs` Lottie assets: sourced from `googlefonts/noto-emoji-animation` (CC BY 4.0).
3. **Last-Resort Safety Net** — Render the native OS glyph only when **both** the primary pack and Google Noto are unavailable (e.g. first-run completely offline before Noto is cached).

Always pull assets directly from the official open-source upstream repositories (`microsoft/fluentui-emoji`, `googlefonts/noto-emoji`, `googlefonts/noto-emoji-animation`), never from Emojipedia.
