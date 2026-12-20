# Enforce Messaging-Native Flat UI Architecture

**CRITICAL INSTRUCTION FOR ALL AGENTS:**
Whenever building or editing Flutter UI screens and widgets, follow `.agents/skills/messaging-native-ui/SKILL.md`:

- **No generic `Card()` wrappers, `BoxShadow`, or boxed rounded borders** around list rows, settings items, chat tiles, profile sections, or feed posts.
- **Edge-to-edge full-bleed rows** sitting directly on `colors.background` / `colors.surface` with `0.5dp` hairline `Divider`s (`indent: 76` for avatar rows, `indent: 16` for standard rows).
- **Settings & grouped sections** use full-bleed tonal blocks separated by a `10dp–12dp` recessed band with `0.5dp` top/bottom hairlines and compact `13sp FontWeight.w600` section headers (`EdgeInsets.fromLTRB(16, 16, 16, 6)`).
- **Rounded containers (`12–24dp`) are reserved strictly** for message bubbles/media frames, floating input/search pills, compact badges/chips (`24–32dp` tall), modal bottom sheets (top radius `20dp` + `36×4dp` drag handle), and system event pills.
- **Use `AppBar(elevation: 0)`** with tonal surface separation instead of drop shadows.
