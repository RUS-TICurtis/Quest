---
trigger: always_on
description: Enables persistent user-defined prompt queues, sequential task execution, scheduled prompt triggers, and rate-limit/session recovery across Antigravity IDE, Antigravity 2.0, VS Code, and CLI agents.
---

# Coding Agent Prompt Queue & Sequence Guard (IDE + CLI)

1. **Shared Cross-IDE Queue (`.agents/queue.json`):** Maintain `.agents/queue.json` as the single source of truth across **Antigravity IDE, Antigravity 2.0, VS Code (Copilot/Cline/Roo), and CLI tools**. Any queued or scheduled step added in one IDE is immediately visible and resumable in the others.
2. **Startup & Auto-Resume Check:** Whenever the user starts a session with `"resume queue"`, `"run queue"`, `"check schedule"`, or opens a workspace with `"autoStartOnOpen": true` in `.agents/queue.json`, check for due `"pending"` or interrupted `"in_progress"` items (`scheduledAfter == null || now >= scheduledAfter`) and execute them sequentially.
3. **Atomic Checkpointing (Quota & Account-Switch Safe):**
   - Set `"status": "in_progress"` before editing files, and `"status": "completed"` (with modified file paths + 1-line summary) immediately after `flutter-lean` verification passes.
   - If you hit a rate limit, daily token cap, or switch accounts/profiles, the incomplete step stays `"in_progress"` / `"pending"` so `"resume queue"` continues cleanly without repeating finished steps.
4. **Scheduled Prompts:** Respect `"scheduledAfter"` ISO-8601 timestamps on queued items—skip items whose scheduled time has not arrived yet, and use `.agents/scripts/wake_ide_queue.ps1` when running due tasks while the IDE is closed.
5. **Load Full Skill:** Load `.agents/skills/agent-task-sequencer/SKILL.md` whenever managing, reordering, scheduling, or executing queued agent prompts.
