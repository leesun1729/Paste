# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project status

The app is now a **pure native macOS app** (SwiftUI + AppKit, Swift Package Manager, macOS 14+ target) in
`desktop-native/`. It replaced the old Swift-shell + Next.js/WebView architecture. `frontend/`, `backend/`
and `desktop-native/LegacySourcesBackup/` are legacy and not part of the build (the SPM target only compiles
`Sources/Paste`).

## Common Commands

```bash
# Build + package (Paste.app and Paste.dmg) — the supported way
bash /Users/leesun/Paste/package.sh

# Rebuild and relaunch during development
pkill -f "/Users/leesun/Paste/Paste.app/Contents/MacOS/Paste"
bash /Users/leesun/Paste/package.sh
open /Users/leesun/Paste/Paste.app
open /Users/leesun/Paste/Paste.app            # second open triggers reopen → shows main window (accessory app)

# Manual build
cd desktop-native && swift build -c release --sdk /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk

# Regenerate logo assets (App icon, iconset -> icns, menu bar glyph) from BrandMark.swift
SDK=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
swiftc -O -sdk "$SDK" -target arm64-apple-macos14.0 -o /tmp/paste-icon-gen \
  scripts/icon-generator/main.swift desktop-native/Sources/Paste/DesignSystem/BrandMark.swift
/tmp/paste-icon-gen desktop-native/Sources/Paste/Resources /tmp/Paste.iconset
iconutil -c icns /tmp/Paste.iconset -o desktop-native/Sources/Paste/Resources/AppIcon.icns

# Data
~/Library/Application Support/Paste/items.json     # array of ClipboardItem JSON
~/Library/Application Support/Paste/Images/        # captured image files
defaults read com.paste.clipboard                  # settings (paste.settings.*) + saved window frame
```

### Toolchain quirk (important)

The macOS 27.x SDK's SwiftUI declares `@State`/`@Observable`-style features as macros backed by `SwiftUIMacros`,
whose compiler plugin is **not shipped** with Command Line Tools — a plain `swift build` fails with
`external macro implementation type 'SwiftUIMacros.StateMacro' could not be found`. Build against
`/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk` instead (it still has every Liquid Glass API).
`package.sh` auto-detects that SDK and passes `--sdk`; do the same for any manual build. SourceKit/IDE
diagnostics may still show false errors about `StateMacro`; ignore them if the `package.sh` build succeeds.

## Architecture

### App shell (`App/AppDelegate.swift`, `App/Panels.swift`, `main.swift`)

- `main.swift` creates `NSApplication` with `.accessory` activation policy and `AppDelegate` (no storyboard/xib).
- `AppDelegate` owns `AppSettings`, `ClipboardStore`, `ToastCenter`, `PermissionState`, `PasteService`,
  `HotkeyManager`, `AppActions`, `ClipboardMonitor`, and `MainWindowController` / `PopupWindowController`.
  It applies theme, syncs launch-at-login, wires callbacks, starts the monitor, registers the hotkey
  (retries with fallback every 2s up to 15× in case another instance holds it), and tracks the last external
  frontmost app via `NSWorkspace.didActivateApplicationNotification` (ignores own pid).
- Status bar item (`NSStatusBar.system`): template image `StatusBarIcon.png` from bundle or SF Symbol
  `paperclip`. Left click toggles main window; right/control click shows menu (Show Paste, Quick Paste,
  Pause Monitoring checkmark, Settings…, Quit). First launch auto-shows main window once via
  `paste.hasLaunchedBefore`; `applicationShouldHandleReopen` shows it on reopen.
- Both windows are borderless transparent `NSPanel` subclasses (`MainPanel`, `PopupPanel`) that override
  `canBecomeKey` (main also `canBecomeMain`), level `.statusBar`,
  `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]` (needed to float over fullscreen apps;
  never add `.moveToActiveSpace` — mutually exclusive with `.canJoinAllSpaces`). Content is an
  `NSHostingView` with a clear/transparent panel background and rounded-corner mask.
- `MainWindowController` (1100×700, min 860×560, autosave `"PasteMainWindow"`): restores frame synchronously
  with `setFrameUsingName`, validates it intersects some `NSScreen.visibleFrame` (stale frames can end up
  off-screen after display changes), otherwise centers. Local key monitor implements main shortcuts
  (⌘F search, ⌘, settings, ⌘C copy, ⌘W hide, ⌘Q quit, ↑/↓, Return, Delete, Esc when not editing — checks
  `firstResponder is NSTextView`).
- `PopupWindowController` (640×560): positions top-center of the screen visible frame (or near the mouse if
  `settings.showNearMouse`), slides/fades in, hides on click outside; local key monitor: ↑/↓, Return paste,
  ⌥Return copy only, Esc hide, ⌘P pin. It focuses the search field via `.popupDidShow` notification.
- Cross-view notifications are declared in `Views/Main/MainView.swift`: `.focusMainSearch`, `.blurMainSearch`,
  `.openMainSettings`, `.mainEscape`, `.hideMainWindow`, `.popupDidShow`, `.popupDidHide`.

### Clipboard capture (`Services/ClipboardMonitor.swift`)

Polls `NSPasteboard.general.changeCount` every 0.4s on the main run loop (`.common` mode). Skips when paused,
processing, when Paste itself is frontmost, or when the pasteboard carries a concealed/transient type
(`org.nspasteboard.ConcealedType`, `org.nspasteboard.TransientType`, `AutoGeneratedType`,
`de.petermaurer.TransientPasteboardType`, 1Password types, `com.apple.is-sensitive`) and
`settings.ignoreConfidential` is on. Priority: files (file URLs via `readObjects(forClasses: [NSURL.self],
options: [.urlReadingFileURLsOnly: true])` → `.file`) → images (`NSImage(pasteboard:)` → CGImage → saved in
background via `ImageStore.shared.save(cgImage:)`) → text (1M char cap, type via `ContentDetector.detectType`).
After Paste writes to the pasteboard itself it calls `monitor.syncChangeCount()` so its own writes are not
re-recorded. `PasteService.writeToPasteboard` writes image (via `ImageStore.image`), file URLs or text.

### Store & persistence (`Services/ClipboardStore.swift`, `Services/ImageStore.swift`, `Models/ClipboardItem.swift`)

- `ClipboardStore: ObservableObject` with `@Published items` (dedupe by SHA-256 `contentHash`, newest first,
  pinned-first ordering in `filteredItems` / `popupFilteredItems`), `filter`, `searchQuery`, `sort`,
  `selectedItemID`, `popupQuery`, `popupIndex`, `lastDeleted` (undo), `viewMode` lives in settings.
  `record` bumps timestamp/useCount on duplicate; `trimToMax` (min 50) and `applyRetention` never evict
  pinned/favorite items first. Debounced save (0.25s) on a background serial queue with atomic writes;
  `flushSave()` synchronous on terminate. On load: migrate legacy UserDefaults (`paste-clipboard-items` +
  legacy base64 images and legacy settings keys `darkMode`, `retentionDays`, `maxItems`, `hotkey`, removing
  the old key), decode, prune orphan images, apply retention/trim. Backup export/import uses
  `BackupArchive { version, exportedAt, items, images: [fileName: Data] }` (base64 via JSONEncoder).
- `ClipboardItem`: `id`, `content`, `type: ClipboardType` (text/code/url/email/phone/json/color/markdown/
  html/image/file), `contentHash`, `imageFile/imageWidth/imageHeight/imageByteCount`, `fileURLs`,
  `sourceAppName/BundleID`, `timestamp`, `isPinned`, `isFavorite`, `useCount`, plus computed
  preview/counts/`matches(query:)` and `LegacyClipboardItem` for migration.
- `ImageStore` (singleton): saves captures (downscale >2560px, PNG if alpha else JPEG 0.86) into
  `StoragePaths.imagesDirectory`, thumbnails via `CGImageSourceCreateThumbnailAtIndex` with NSCache,
  `pruneOrphans`, `deleteAll`, `totalBytes`.
- `ContentDetector`: detect order color → json → url → email → phone → html → markdown → code → text;
  `parseColor` handles named CSS colors, hex (3/4/6/8), rgb(a), hsl(a); `highlighted(_:query:accent:)` builds
  an `AttributedString` with bold accent matches.

### Global hotkey, paste, actions

- `HotkeyManager` uses Carbon `RegisterEventHotKey` / `InstallEventHandler` (signature `0x50535432`) — no
  Accessibility permission needed for the hotkey. `Hotkey` (in `AppSettings.swift`) stores keyCode + Carbon
  modifier flags, default keyCode 9 (`V`) + cmd+shift, `display` formats ⌃⌥⇧⌘, `from(event:)` powers the
  settings key recorder.
- `PasteService`: writes item to pasteboard, hides panels (`onHidePanels`), and if `autoPaste` and
  `AXIsProcessTrusted()` and there is a last external app, activates it and posts ⌘V (CGEvent keyCode 9 with
  `.maskCommand`, `.cghidEventTap`) after activation (observer + 0.35s fallback). Otherwise reactivates the
  previous app and returns false (AppActions shows a "copied" / "grant Accessibility" toast).
- `AppActions` centralizes UI commands: copy/paste/delete (with Undo toast)/clearAllData/togglePin/Favorite/
  openURL/composeEmail/revealFiles/revealImage/revealStorage/togglePauseMonitoring/exportBackup/importBackup
  (`NSSavePanel`/`NSOpenPanel` with `UTType.json`)/uninstallApp (confirm alert, clears defaults + storage,
  recycles the `.app` bundle, terminates)/quit.
- `SystemServices.swift`: `Permissions` (`AXIsProcessTrusted`, prompt + open Accessibility settings pane),
  `PermissionState` observable refreshed by 1s timer + app-active, `LaunchAtLogin` (`SMAppService.mainApp`),
  `SoundPlayer` (`NSSound` "Pop"/"Tink"). `ToastCenter` publishes a transient `ToastMessage` (auto-dismiss
  2.6s, optional action button). `AppSettings` persists under `paste.settings.*` with legacy fallbacks;
  `t(_:)` / `f(_:args...)` localize via `Localization.swift` (`Language.system` → zh when preferred).

### Design system & glass (macOS 26 Liquid Glass)

`DesignSystem/BrandMark.swift` is the single source of truth for the logo: `BrandPalette`, `BrandGeometry`
(normalized 0–1 tile coordinates), `BrandRenderer` (Canvas drawing of the full-color tile + stacked-sheet
clipboard glyph and the monochrome template glyph), and the SwiftUI views `BrandTile`, `BrandGlyph`, and
`BrandMark` (sidebar header 26 pt, Settings About 42 pt). `scripts/icon-generator/main.swift` compiles
together with this file (see README for the command) and renders `AppIcon.png` (1024 master), the ten
`iconset` PNGs used by `iconutil` to produce `AppIcon.icns`, and `StatusBarIcon.png` (36×36 black+alpha
template, displayed at 18 pt by `AppDelegate`). Keep the App icon, menu-bar glyph, in-app BrandMark and
DMG volume icon in sync by editing BrandMark.swift and regenerating assets — don't reintroduce an SF
Symbol clipboard mark.

`DesignSystem/Glass.swift`:
- `GlassBackdrop(cornerRadius:)`: the window background. On **macOS 26+** it is ONLY
  `Rectangle().fill(.clear).glassEffect(.regular, in: .rect(cornerRadius:))` plus a
  `Color(nsColor: .windowBackgroundColor).opacity(0.52 dark / 0.62 light)` legibility tint on top.
  Do **not** layer an `NSVisualEffectView` underneath or tint more — that turns the panel milky/opaque
  (verified with a material comparison lab). On macOS <26 it falls back to
  `NSVisualEffectView(.underWindowBackground, .behindWindow)` + gradient tint.
  The panel must be transparent/borderless for `.glassEffect` to sample behind-window content.
- `GlassCard` uses `.glassEffect(.regular, in:)` on macOS 26+ (fallback primary-opacity fill + stroke);
  `TranslucentSurface`, `GlassPillButtonStyle` (`.glassEffect(.regular.tint(...).interactive())` on 26+),
  `HoverIconButton`, `ToolbarIconButton`, `BrandMark`, `TypeIconBadge`, `TypeBadge`, `Keycap`,
  `SourceAppIcon` (NSWorkspace app icon cache), `RelativeTimeText`, `EmptyStateView`.
- `GlassBorder` adds a gradient stroke overlay (`.glassBorder(cornerRadius:)`).

### Views

- `Views/Main/MainView.swift` — GeometryReader; `HStack(SidebarView 214pt | divider | VStack(MainHeaderView +
  list/detail or SettingsView))` inside rounded glass backdrop; shows `DetailPane` (292pt) only when width
  ≥ 960 and not in settings; `ToastOverlay` anchored bottom.
- `SidebarView`: brand + hotkey keycap, Library (all/favorites/pinned) and Types (ClipboardCategory) rows
  with counts, bottom storage card (bytes + progress + `N / max`), monitoring toggle row, Settings row.
- `MainHeaderView`: filter title, count pill, paused badge, search field (⌘F hint / clear), list/grid
  view-mode toggle, sort menu, detail toggle.
- `ClipboardListView`: list rows (`ClipboardItemRow`), grid cards (`ClipboardGridCard`, adaptive 170–224pt),
  empty states (with Clear Search action), scroll-to-selection; row tap selects, double-tap copies,
  context menu (`ClipboardContextMenu`); query highlighting; selected state uses tinted `.glassEffect` on
  macOS 26.
- `DetailPane`: type badge, per-type preview card (image with dimensions/file size, color swatch, URL/email
  actions, file list, code/JSON/text with prefix 4000 chars), info card, Copy/Paste buttons, pin/favorite
  chips, delete.
- `Views/Popup/PopupView.swift`: search field bound to `store.popupQuery` (focus on `.popupDidShow`),
  optional Accessibility banner when autoPaste on but not trusted, `PopupItemRow` list (hover updates
  `popupIndex`, `.popupScrollNonce` triggers scroll-to-selected), footer key hints + count.
- `Views/Settings/SettingsView.swift`: sections Appearance (theme/language chips), Behavior toggles,
  Shortcut (`KeyRecorderButton` local keyDown monitor; ignores modifier-only keys, Esc cancels, conflict
  error), Startup (launch at login with inline error), Data (retention chips 7/14/30/90/forever, max items
  500/1000/2000/5000, storage summary, reveal/export/import, Clear All Data alert), Privacy, Permissions
  (AX status pill + open settings), About (version, Uninstall, Quit).

### Packaging (`package.sh`)

Bundles `Paste.app` (Info.plist with `LSUIElement=true`, bundle id `com.paste.clipboard`, version 2.0.0,
`AppIcon.icns`/`AppIcon.png`/`StatusBarIcon.png` from `Sources/Paste/Resources`), ad-hoc codesigns, and
creates `Paste.dmg` via a temp staging dir. The DMG is first created as a read-write image, mounted, given
`.VolumeIcon.icns` plus `SetFile -a C` on the mounted volume root (Finder ignores the icon unless the
custom-icon attribute is set on the mounted volume; setting it on the staging folder before
`hdiutil create -srcfolder` does not survive), detached, and converted to compressed UDZO. SwiftPM excludes
`Resources` from the target (`Package.swift`) since icons are copied into the bundle manually. It prints
install/Accessibility instructions at the end.

## macOS quirks / tips for working on this app

- The app is an **accessory (LSUIElement) app**, so `open Paste.app` on a fresh launch only runs
  `applicationDidFinishLaunching` — the main window auto-shows only on first launch. Call `open` a second
  time (triggers `applicationShouldHandleReopen`) to show the main window during testing.
- Testing shortcuts via `osascript -e 'tell application "System Events" to keystroke "v" using {command down,
  shift down}'` works; UI clicks via `tell application "System Events" to click at {x, y}` use
  top-left-origin screen points (screenshot pixels ÷ 2 on Retina, scaled by 2000/1920 for the displayed
  2000×1125 preview). Check on-screen windows with `/usr/bin/python3 -c "import Quartz; ..."`.
- The machine has two non-mirrored displays (`Mi Monitor` 1920×1080 primary at (0,0), `Built-in Retina
  Display` at (169,-956,1470,956)); a saved window frame can legitimately live on the built-in screen.
  `screencapture -x` captures only the primary. `screencapture` fails while the screen is locked.
- Clipboard capture ignores changes while Paste itself is frontmost (by design) — activate another app
  before `pbcopy` when testing capture. `pasteService` writes sync the monitor's changeCount so pasted items
  aren't re-recorded.
- Accessibility permission is required only for simulated ⌘V (auto-paste). It must be re-granted after
  reinstalling if the ad-hoc signature changes.
- `GlassBackdrop` requires the window to stay transparent; `hosting.layer?.cornerRadius` / masksToBounds is
  set on the hosting view, so decorations must live inside the SwiftUI view.
- SourceKit diagnostics mentioning `SwiftUIMacros.StateMacro` are the SDK/CLT issue above, not real errors
  when `package.sh` builds cleanly.
