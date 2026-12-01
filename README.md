# Claude Pulse

A macOS menu-bar app + desktop widget that shows what your Claude Code sessions are doing in the background — live.

## What it does

- **Menu bar**: a `sparkles` icon that shows "N active". Click to open a window listing every known session: name, project, status dot, a live "what it's doing" line (the most recent action from the transcript — e.g. "Running git status", "Editing AppState.swift"), in-flight task count, token usage, and elapsed time. Goes red if a session looks stuck (busy but silent for 2+ minutes).
- **Desktop widget**: small and medium sizes. Small shows the top active session; medium lists up to five. If Claude Pulse isn't running it says so.

## How it works

Claude Code keeps (undocumented) state files on disk. Claude Pulse watches them:

| File | Used for |
|---|---|
| `~/.claude/sessions/<pid>.json` | Live registry of every running session (pid, cwd, status, timestamps). Files disappear when the session exits. |
| `~/.claude/jobs/<short>/state.json` | Background-job state (name, detail, tokens, in-flight counts, color). |
| `~/.claude/projects/<cwd>/<sessionId>.jsonl` | The transcript. Tailled incrementally (byte-offset per session) to extract the latest assistant action. |

- A 5-second timer plus FSEvents on the three directories drive re-scans; liveness is checked with `kill(pid, 0)`.
- When anything changes, the app writes a small bridge file (`~/Library/Containers/com.claudepulse.ClaudePulse.ClaudePulseWidget/Data/state.json` — inside the widget extension's own container) and asks `WidgetCenter` for a timeline reload, throttled to at most one per 15 s (macOS 27's chronod defers more frequent reloads, and the file itself is always current). The widget re-reads the bridge file on every reload and also self-refreshes every 60 s as a backstop.

**Caveat**: these file formats are not a documented, versioned API — they can change or move in future Claude Code releases. All decoding is defensive (every field optional, unknown values tolerated) and paths are centralized in `Shared/PulsePaths.swift`, so a breakage should degrade gracefully rather than crash, and is a one-file fix.

## Building

Xcode 26+. Open `ClaudePulse.xcodeproj`, pick the **ClaudePulse** scheme, run. (Deployment target macOS 14.0 — the floor for desktop widgets and `@Observable`.)

**Dev-time gotcha**: replacing the installed app (`rm -rf /Applications/ClaudePulse.app` + copy) re-registers the widget extension with a *new* PlugInKit registration, and a widget already placed on the desktop keeps pointing at the old one — it then shows the "isn't running" state forever, even though the app is healthy. Remedy: remove the widget from the desktop and add it again after any such reinstall.

Sandboxing is deliberately split: the **widget extension is sandboxed** — on macOS 27, PlugInKit silently refuses to register a widget extension that isn't signed with the app-sandbox entitlement, and it will never appear in the gallery without it. The **host app is not sandboxed**: the whole point is reading `~/.claude`, which a sandbox would forbid. A sandboxed widget extension runs in its *own* container (not the host's), so the bridge file lives inside that extension container — the extension's own home, which its sandbox lets it read — and the non-sandboxed host writes there freely (same user, no restrictions). This deliberately avoids App Groups, which would force Xcode to register the group against a developer account. The non-sandboxed host means the app can't be distributed via the Mac App Store; sign with a Developer ID / ad hoc and run from anywhere.

## Layout

```
Shared/          code compiled into both targets
  PulsePaths     every filesystem path the app touches (fix things here if the CLI moves)
  PulseModels    RegisteredSession / JobState / PulseSession / PulseState
  PulseScanner   merges sessions + jobs, staleness, sorting
  ActionFormatter  tool_use input → human line
  TranscriptTailer  incremental byte-offset tail of .jsonl transcripts
  StateBridge    app→widget state-file bridge
  PulseWidgetKind
ClaudePulse/     the app: AppState (watcher + refresh loop), MenuBarView
ClaudePulseWidget/  the widget extension
```

## Known limitations / post-v1 ideas

- No "recently finished" history (session files vanish on exit).
- No click-to-open-session (menu bar / widget interaction model to be designed).
- Login item ("open at startup") if you want the widget to work hands-off.
- Multi-user / non-default-home edge cases untested.
