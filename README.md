# PencereBöl

A small macOS menu bar window splitter with a Liquid Glass look. Drag a window by its title bar, drop it into a zone, and it **stays locked** there. Drag the seam between two windows and both sides follow.

> 🇹🇷 Türkçe açıklama aşağıda.

## Features

- **Drag to a zone.** While you drag a window, a glass "ghost" shows exactly where it will land; the window itself stays on top and sharp. Drop it and it snaps into place and stays locked: if something nudges it, it goes back.
- **Layouts:** 2 halves, 3 columns, 4 quarters. Every monitor has its own dividers.
- **Live seams.** Move the pointer near the line where two locked windows meet and a slim glass handle appears; drag it and both sides resize live. In the 4-quarter layout the top and bottom rows are adjusted separately. Dragging a window's inner edge works too.
- **Apps that won't shrink.** If an app refuses to go below its minimum size, the divider stops at that limit instead of fighting it.
- **Split on drop.** Drop a window into the bottom quarter of a half that's already taken, and the existing window moves to the top quarter instead of being replaced.
- **Respects you.** Double-clicking the title bar, the green button, or *Window ▸ Fill* releases the lock instead of snapping back. Hold **⌥** while dropping to move a window freely.
- **Closing only empties that zone.** Other windows keep their place and size.
- **Menu bar map.** A live mini map of each monitor shows real windows (locked and free), lets you drag the dividers, click a zone to place the frontmost window there, double-click to fill the screen, and right-click to swap.
- **Remembers.** After a relaunch, windows already sitting in zones are locked again (only when a screen has at least two).

### Keyboard shortcuts (place and lock)

| Shortcut | Zone |
|---|---|
| ⌃⌥← / ⌃⌥→ | Left / right half |
| ⌃⌥↑ / ⌃⌥↓ | Top / bottom half |
| ⌃⌥U I J K | Quarters |
| ⌃⌥D F G | Thirds |
| ⌃⌥↩ | Full screen |
| ⌃⌥C | Center |
| ⌃⌥⌫ | Unlock |

## Requirements

- macOS 13 or later. With Xcode 26 / Swift 6.2 on macOS 26 you get real Liquid Glass (`glassEffect`); otherwise it falls back to frosted materials.
- Xcode or the Command Line Tools (`swiftc`). No Xcode project, no dependencies.

## Build, run, test

```bash
./build.sh   # builds build/PencereBol.app and installs a copy to /Applications
open /Applications/PencereBol.app
./test.sh    # unit tests for the layout math (no GUI needed)
```

`build.sh` signs with the first *Apple Development* or *Developer ID Application* certificate in your keychain so the Accessibility permission survives rebuilds; set `PENCEREBOL_SIGN_IDENTITY` to choose one, or it falls back to ad-hoc signing. Set `PENCEREBOL_KURMA=1` to skip the copy to `/Applications`.

The running copy lives in `/Applications` on purpose: an app running from an external disk crashes (SIGBUS) if that disk briefly disconnects.

## Permissions

PencereBöl needs **Accessibility** access to move other apps' windows: *System Settings ▸ Privacy & Security ▸ Accessibility*. macOS's own edge tiling can get in the way; you can turn it off in *System Settings ▸ Desktop & Dock*.

## How it works

- Windows are read and moved through the Accessibility API (`AXUIElement`); a 0.4 s loop puts locked windows back if something else moved them.
- Global mouse monitors detect title-bar drags; the overlay panel is ordered directly below the dragged window (`CGWindowList` lookup).
- Hotkeys use Carbon `RegisterEventHotKey`, which needs no extra permission.
- Pure layout math (zone frames, dividers, hit testing, minimum-size limits, multi-monitor coordinate flips) lives in `Sources/Geometri.swift` and is covered by `Tests/`.
- [SCENARIOS.md](SCENARIOS.md) lists every behavior and edge case with its verification status.

Identifiers in the code are Turkish (the project started that way); comments explain the intent.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Issues and pull requests are welcome.

## License

[MIT](LICENSE)

---

## Türkçe

Menü çubuğunda yaşayan, Liquid Glass görünümlü bir macOS pencere bölme uygulaması. Pencereyi başlığından sürükleyip bir bölmeye bırak; orada **sabit kalır**. İki pencerenin birleştiği çizgiyi sürükle, iki taraf birlikte kayar.

- **Bölmeler:** 2 yarı, 3 sütun, 4 çeyrek; her monitörün çizgileri ayrı.
- **Dikiş tutamakları:** Pencerelerin birleştiği yere yaklaşınca ince cam tutamak belirir. 4 çeyrekte üst ve alt satır ayrı ayarlanır.
- **Küçülmeyen uygulamalar:** Çizgi uygulamanın sınırında durur, geri sekmez.
- **Bölünerek yer açma:** Dolu bir yarının altına bırakınca oradaki pencere üste çekilir.
- **Büyütmeye saygı:** Başlığa çift tıklama, yeşil düğme ya da "Doldur" sabitliği kaldırır. ⌥ basılı bırakırsan pencere serbest kalır.
- **Menüdeki harita:** Her monitörün canlı haritası; gerçek pencereler, çizgiler, tıkla-yerleştir, çift tıkla-ekranı kapla, sağ tıkla-yer değiştir.

Derleme: `./build.sh`, çalıştırma: `open /Applications/PencereBol.app`, testler: `./test.sh`. İlk açılışta Erişilebilirlik izni ister.
