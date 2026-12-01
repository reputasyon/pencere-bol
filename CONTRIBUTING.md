# Contributing

Thanks for helping! A few notes to keep PencereBöl solid:

1. **Build and test before a PR:** `./test.sh` (must be green) and `./build.sh`.
2. **Layout math goes in `Sources/Geometri.swift`** and gets a test in `Tests/main.swift`. Keep it free of AppKit/AX so it stays testable.
3. **Behavior changes update [SCENARIOS.md](SCENARIOS.md):** add or adjust the row and say how it was verified (unit test, observed, or needs a manual check).
4. **Feel matters.** Changes to dragging, seams or the menu should follow macOS conventions: system controls, SF Symbols, short spring animations, no explanatory paragraphs in the UI.
5. **Multi-monitor:** remember that secondary screens can have negative or odd coordinates; convert between AX (top-left) and Cocoa (bottom-left) only with the primary screen's height (`Geometri.cevir`).
6. Code identifiers are Turkish; English or Turkish comments are both fine.

Bug reports are most useful with: macOS version, monitor arrangement, the app involved, and the log lines from
`log show --last 10m --predicate 'subsystem == "local.pencerebol"'`.
