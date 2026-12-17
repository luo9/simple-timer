# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Timer is a lightweight macOS menu-bar timer (LSUIElement, no Dock icon). A small borderless floating window shows `MM:SS` on top of every Space; a status-bar menu provides count-up, pause/resume, stop and 5–30 min presets. See README.md for the user-facing feature list — it is the functional spec.

## Build & Development Commands

```bash
make             # clean → build → open
make build       # build without signing
make package     # ad-hoc sign + zip → dist/Timer.app.zip
make test        # unit tests (Timer scheme)
make uitest      # UI tests (TimerUITests scheme)
make lint        # SwiftLint
make format      # SwiftLint --fix
```

## Architecture

Four source files in `Timer/`:

- `TimerModel.swift` — pure value types, no AppKit. `TimerModel` is the whole state machine: `idle | running(end) | paused(offset)`. Everything is derived from a single anchor `offset = end - now`: positive = countdown remaining, ≤ 0 = overtime / count-up elapsed. Count-up is just `end = now`; countdown auto-flows into overtime without extra state. `DigitInput` handles the 4-digit `MMSS` edit buffer.
- `TimerController.swift` — owns the model, the floating window (`FloatingWindow`, max window level, all Spaces), the status item and menu. All mutations go through `update { }` → `render()` + `scheduleTick()`. A single tick `Task` exists only while running and wakes exactly when the displayed second changes (`timeUntilNextChange`). `render()` only reads the model, so extra renders are harmless. Posts the completion notification on the countdown → overtime phase transition.
- `TimerView.swift` — display + input only (double-click edit, right-click/two-finger tap pause, Return/Escape/Delete). Reports intents via `onCommit` / `onTogglePause` closures; holds no timer state.
- `AppDelegate.swift` — `static main()` entry point (no nib), notification authorization/presentation.

Colors: black = counting, orange = last 60 s, red = idle/overtime/count-up, gray = paused.

## Testing

- `TimerTests`: unit tests for `TimerModel` and `DigitInput` (inject `now:` dates; no sleeping).
- `TimerUITests`: launch, keyboard entry, Escape cancel. Interact via `app.staticTexts[...]` — the borderless window is not exposed as an XCUI `Window`.

## Development Requirements

- macOS 14 (Sonoma) minimum target
- Xcode with Swift 6 language mode
- SwiftLint (`brew install swiftlint`)
- No external dependencies beyond system frameworks
