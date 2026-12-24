# Dockiko

Make your Dock your own: set up the real Dock easily, put a Dock of your own on the screen, and find anything with one shortcut.

> **Beta.** Free, and still being built. Things can change or go wrong.

### [⬇︎ Download Dockiko](https://github.com/catelixs/Dockiko/releases/latest/download/Dockiko.dmg)

macOS 13 or newer · Apple Silicon and Intel · free

- **The real Dock, made easy**: size, magnification, place, hiding faster (no waiting, quicker sliding), the effect when a window gets small, recent apps off, and empty spaces to make groups. A small example shows your choice before you apply it.
- **Always a way back**: before its first change Dockiko keeps a copy of your Dock settings. **Back to my old Dock** puts them back with one click; your apps stay where they are.
- **My Dock**: a Dock of Dockiko itself, next to the real Dock or in its place. Six themes (Sun, Glass, Night, Wallpaper, which takes the colour of your wallpaper, also a [Velieko](https://github.com/catelixs/Velieko) wallpaper, Match and Own, with two colours of your own), folders with apps such as "Work" or "Games", magnification, and the apps that are open. Choose what happens when an app opens: bounce, one big jump, pop, wiggle, glow or nothing. My Dock can hide by itself: it slides away over the edge and comes back when you move the mouse there. **Find match** makes a theme from the colours of your wallpaper, also a Velieko video, and changes along with it.
- **Edit My Dock** with a live preview: drag to change the order, drop apps on My Dock to keep them, or add the apps that are open now with one click. **Save My Dock in a file** to keep or share it, and **import** a Dock from someone else.
- **Profiles**: keep several Docks, for example *Work* and *Free time*, and switch from the window, the menu bar icon or the search bar.
- **Search bar** with ⌥ Space (or another shortcut): apps, files and folders, a small calculator (`12*4+3`, `20%`, `(5+3)/2`), and quick actions such as showing My Dock, switching to a profile or opening an app of the family; the empty search bar shows them. In the same theme as My Dock.
- Want ⌘ Space? Dockiko explains how to turn it off for Spotlight; it never changes that by itself.
- Nine themes for the window itself, the same as in the other apps of the family, and Nuviko can set them all at once.
- English and Dutch

### What Dockiko does not do

macOS has no public way to change the colours, shape or animations of the real Dock. Apps that do it need System Integrity Protection turned off. Dockiko never does that and never asks you to: it only uses the settings macOS itself has for the Dock (the same ones as `defaults write com.apple.dock`), and everything else happens in My Dock. Other app icons are the work of Ikooniko.

## Install

Needs macOS 13 or newer, on Apple Silicon or Intel.

1. [Download](https://github.com/catelixs/Dockiko/releases/latest/download/Dockiko.dmg) and open **Dockiko.dmg**, and drag **Dockiko** to **Applications**.
2. Open Dockiko. macOS says it *could not verify* that Dockiko is free of malware. Click **Done** (not *Move to Trash*).
3. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to Dockiko. Confirm with your password or Touch ID.

You only do this once: every version of Dockiko is signed with the same certificate, so macOS does not ask again, also not after an update.

**Why the warning?** Apple only trusts apps from developers who pay for a developer account and send every version to Apple to be checked. Dockiko is a free hobby project without that account. All the source code is here, so anyone can check it or build the app themselves.

## Remove

1. If Dockiko changed your real Dock, choose **Back to my old Dock** first (in the menu bar icon or on the Real Dock page).
   Quitting Dockiko also brings back a real Dock that My Dock was hiding. At any time, ⌥⌘D shows a hidden Dock.
2. Quit Dockiko and move `Dockiko.app` from Applications to the Trash.
3. To also remove your settings: delete `~/Library/Application Support/Dockiko` and `~/Library/Caches/Dockiko`.
   If you turned on "Open at login", it goes away together with the app.

## More apps

Dockiko is part of a family of small, free apps for your Mac. They share one style and work together.

**Try [Nuviko](https://github.com/catelixs/Nuviko)** (beta): it installs and updates all of them with one click, and after Nuviko itself you don't see the macOS warning again.

| App | What it does |
|---|---|
| [**Velieko**](https://github.com/catelixs/Velieko) | Bring your desktop to life: your own videos and photos, or calm, moving landscapes, with a clock. |
| [**Curviko**](https://github.com/catelixs/Curviko) | Make your cursor your own: custom cursors, trails, click effects and a little buddy. |
| [**Widiko**](https://github.com/catelixs/Widiko) | Desktop widgets you design yourself: clocks, weather, photos. |
| **Ikooniko** | Coming soon: make your icons your own: other icons, folder colours and packs for your whole Mac. |

## Privacy

No account, no ads, no tracking, nothing is counted. Dockiko works without internet. Files are found with the index macOS already keeps, on your Mac; the apps you opened from the search bar are remembered only on your Mac, and **Forget** clears them. Once a day Dockiko asks GitHub for a new version; you can turn that off, and it only installs one when you click **Install**.

Settings are in `~/Library/Application Support/Dockiko`, with the copy of your original Dock settings (`Original Dock.plist`).

## Support

Dockiko is free and stays free. Like it? You can [buy us a coffee on Ko-fi](https://ko-fi.com/catelixs). Nothing in the app is counted or kept for it.

## Build

Needs macOS 13 or newer and the Command Line Tools (`xcode-select --install`); Xcode is not required.

```sh
Scripts/test.sh             # builds and runs the self-test (never touches your real Dock)
Scripts/build-app.sh        # makes build.noindex/Dockiko.app, signed with the family certificate (ad hoc without it)
Scripts/make-dmg.sh         # makes dist/Dockiko.dmg and its .sha256
```

`Scripts/make-icon.sh` draws the icon from `Scripts/build-icon.swift`. Start with `--background` to open without a window (Nuviko does that after an update).

## Licence

MIT, see [LICENSE](LICENSE).
