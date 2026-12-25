# Quest Static Site (Deep Links & Compliance)

Lightweight zero-dependency static site hosted on **Vercel (free tier)** for:
- Android App Links (`/.well-known/assetlinks.json`)
- iOS Universal Links (`/.well-known/apple-app-site-association`)
- Smart deep-link fallback (`/experience/*`, `/stage/*`, `/story/*`, `/communities/*`, `/invite/*` → `open.html`)
- Store compliance pages (`/privacy`, `/terms`, `/delete-account`, `/support`)

## Deploy to Vercel (Free Tier)
1. Import the repo in Vercel and set **Root Directory** to `site`.
2. Leave **Framework Preset** as `Other` (no build command needed).
3. Deploy — Vercel assigns `https://<your-project>.vercel.app`.

## Required Post-Deploy Updates
1. Replace `REPLACE_WITH_RELEASE_SHA256_FINGERPRINT` in `.well-known/assetlinks.json` with your Android release keystore SHA-256 fingerprint (`keytool -list -v -keystore <keystore>` or Play Console App Signing).
2. Replace `REPLACE_WITH_APPLE_TEAM_ID` in `.well-known/apple-app-site-association` with your Apple Developer Team ID.
3. Replace `YOUR_APP.vercel.app` in `android/app/src/main/AndroidManifest.xml` with your actual Vercel domain (and keep `qwst.run` for when you attach a custom domain later).
4. Contact email is currently set to `curtispapaankomahpoku@gmail.com` in the HTML pages (replace with a custom domain email later if desired).
