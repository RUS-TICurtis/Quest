---
name: agent-task-sequencer
description: Manages user-defined manual prompt queues, ordered coding sequences, scheduled prompt execution, and IDE/headless wake-up runs across Antigravity IDE, Antigravity 2.0, VS Code, and CLI agents.
---

# Agent Prompt Queue, Sequence & Scheduled Runner

Use `.agents/queue.json` to let the user line up, reorder, schedule, and reliably execute coding tasks across rate limits, account switches, and closed IDE sessions.

---

## 1. Queue File Schema (`.agents/queue.json`)

```json
{
  "queuePaused": false,
  "autoAdvance": true,
  "autoStartOnOpen": false,
  "runnerMode": "ide",
  "preferredIde": "antigravity",
  "preferredCli": "gemini",
  "items": [
    {
      "id": "step-01",
      "order": 1,
      "title": "Short step title",
      "prompt": "Exact instruction to execute following all active rules.",
      "scheduledAfter": null,
      "status": "pending",
      "retryCount": 0,
      "completedAt": null,
      "summary": null,
      "modifiedFiles": []
    }
  ]
}
```

Valid item statuses: `pending`, `in_progress`, `completed`, `blocked`.

---

## 2. User Queue Commands (Interactive Mode)

- **`"queue: [prompt]"` / `"add to sequence: [prompt]"`:** Append a new `pending` step to `.agents/queue.json` without executing it yet (unless `"run queue"` is requested).
- **`"schedule at [YYYY-MM-DD HH:MM]: [prompt]"`:** Append a step with `"scheduledAfter"` set in ISO-8601 UTC format.
- **`"show queue"` / `"edit queue"`:** Display the numbered list (`order`, `status`, `scheduledAfter`, `title`) so the user can reorder, pause, delete, or tweak prompts before execution.
- **`"run queue"` / `"resume queue"`:**
  1. Check `queuePaused` (if `true`, ask to unpause).
  2. Find the lowest-`order` item where `status` is `"in_progress"` or `"pending"` AND (`scheduledAfter == null` OR `now >= scheduledAfter`).
  3. Set `"status": "in_progress"` and write `.agents/queue.json` immediately before editing code.
  4. Execute the step using all active rules (`flutter-lean`, `<= 650` lines, `inline-bugfix-guard`).
  5. Checkpoint `"status": "completed"` (with `completedAt`, 1-line `summary`, and `modifiedFiles`).
  6. If `autoAdvance` is `true`, continue to the next due step; if a step fails verification twice, set `"status": "blocked"` and pause the queue so bad code never cascades into later steps.

---

## 3. IDE & Closed-Window Execution Modes

### Mode A: Interactive IDE Sequence (Antigravity / Antigravity 2.0 / VS Code Open)
- User queues prompts, edits `.agents/queue.json` directly, and triggers `"run queue"` or `"resume queue"`.
- **Quota / Account-Rotation Recovery:** Because `.agents/queue.json` checkpoints after every step, when an account hits a rate limit, the user can switch profiles or wait for token reset and run `"resume queue"` in a fresh chat with zero lost context.

### Mode B: Timed Auto-Wake of Antigravity / VS Code (When Closed)
- Set `"autoStartOnOpen": true` and `"runnerMode": "ide"` in `.agents/queue.json`.
- Register Windows Task Scheduler to run `.agents/scripts/wake_ide_queue.ps1` every 15–30 minutes.
- If no item is due, the script exits in `< 1s` (0 RAM, 0 API tokens).
- If an item is due, it launches the configured IDE (`antigravity` or `code`) into the workspace folder, where the always-on rule detects `"autoStartOnOpen": true` and runs due steps.

### Mode C: 8GB RAM Low-Memory Headless Fallback
- Set `"runnerMode": "headless"` and `"preferredCli"` (`gemini`, `claude`, or `opencode`).
- `.agents/scripts/wake_ide_queue.ps1` runs the CLI headlessly against `.agents/queue.json` without launching an Electron IDE, leaving full history synced for when the IDE is reopened.
- On rate-limit / HTTP `429` exit, the step remains `"pending"` / `"in_progress"` for automatic retry on the next trigger.

---

## 4. Managing the Windows Scheduled Task (`\QuestAgentQueue`)

Use these commands to activate, inspect, pause, resume, or remove the background scheduler:

| Action | Command |
| :--- | :--- |
| **Activate (create / update, every 15 min)** | `schtasks /Create /F /SC MINUTE /MO 15 /TN "QuestAgentQueue" /TR "pwsh.exe -WindowStyle Hidden -NoProfile -ExecutionPolicy Bypass -File \"C:\Users\Curtis\Documents\_Github\Quest\.agents\scripts\wake_ide_queue.ps1\""` |
| **Check status / next run** | `schtasks /Query /TN "QuestAgentQueue" /FO LIST` |
| **Pause (disable without deleting)** | `schtasks /Change /TN "QuestAgentQueue" /DISABLE` |
| **Resume (re-enable)** | `schtasks /Change /TN "QuestAgentQueue" /ENABLE` |
| **Run immediately (manual trigger)** | `schtasks /Run /TN "QuestAgentQueue"` |
| **Deactivate (remove completely)** | `schtasks /Delete /TN "QuestAgentQueue" /F` |
| **Pause queue only (keep task active)** | Set `"queuePaused": true` in `.agents/queue.json` (the script exits in `<1s` with 0 RAM/tokens) |
