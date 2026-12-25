# Social-Grade Typography & Visual Object Hierarchy Guard

Whenever building, modifying, or reviewing any UI widget or screen:

1. **Follow `social-typography-hierarchy` Strictly:** Load `.agents/skills/social-typography-hierarchy/SKILL.md` for full token definitions and layout rules.
2. **Maximum 3 Weights & 3-Tier Ink Contrast:** Use only Regular (`400`), Medium/SemiBold (`500–600`), and Bold (`700`) — never Thin/ExtraLight/Light/Black. Respect Primary, Secondary, and Tertiary ink tiers (never pure `#000000` on white).
3. **Tabular Figures on Dynamic Numbers:** Always apply `FontFeature.tabularFigures()` to timestamps, unread counts, durations, file sizes, and live timers.
4. **Overflow & Scaling Safety:** Single-line titles must set `maxLines: 1, overflow: TextOverflow.ellipsis`; previews must cap at 1–2 lines; never wrap text rows in rigid `SizedBox(height: ...)` containers that clip at 1.3x text scale.
5. **Media Overlay Protection & Inset Dividers:** Never render raw unbacked text over photos/videos (use gradient scrims, translucent pills, or soft shadows), and inset list dividers to the text-column start offset rather than running under avatars.
