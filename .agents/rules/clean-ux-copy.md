# Enforce Clean UX Copy (Zero Technical Leakage)

**CRITICAL INSTRUCTION FOR ALL AGENTS:**
Whenever writing or editing user-facing UI strings (`Text`, `SnackBar`, `AlertDialog`, `hintText`, `labelText`, `tooltip`, empty states) in Quest, follow `.agents/skills/clean-ux-copy/SKILL.md`:

- **Zero Technical or Vendor Leakage**: Never mention `Supabase`, `Firebase`, `Cloudinary`, `Mux`, `Hive`, `Drift`, `SQLite`, `cache`, `cached`, `database`, `local storage`, `payload`, `bucket`, `endpoint`, `JWT`, `token`, `socket`, or `API` in user-facing text.
- **Short Action Labels**: Keep buttons to **1–3 words** (`Send`, `Save`, `Mute`, `Join`, `Delete`) with no redundant helper sentences explaining obvious icons.
- **Natural Messaging Microcopy**: Use crisp 1–3 word loading/network states (`Sending...`, `Updating...`, `Connecting...`) and plain-language errors (`Couldn't send photo. Tap to retry.`).
