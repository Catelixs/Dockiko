<div align="center">

<a href="https://github.com/Catelixs/Dockiko/releases/latest"><img src="docs/images/readme/hero-en.svg" width="100%" alt="Dockiko: the same Dock as everyone? Your Dock. An orange Dock with app icons"></a>

# Dockiko

**Make your Dock your own.**

[![Download Dockiko](https://img.shields.io/github/v/release/Catelixs/Dockiko?style=for-the-badge&label=Download&color=ee5a36)](https://github.com/Catelixs/Dockiko/releases/latest/download/Dockiko.dmg)
[![macOS 13 or newer](https://img.shields.io/badge/macOS-13%2B-3d1a0c?style=for-the-badge&logo=apple&logoColor=white)](#install)
[![Ko-fi](https://img.shields.io/badge/Support-Ko--fi-ff9a3d?style=for-the-badge&logo=kofi&logoColor=white)](https://ko-fi.com/catelixs)

Free · open source · no account · no tracking · Apple silicon and Intel · in beta

**English** · [Nederlands](README.nl.md)

</div>

The Dock looks the same on every Mac. **Dockiko gives you one of your own**, next to the Dock of your Mac or in its place. You choose the colours, the apps and how it moves. And if you like the normal Dock, Dockiko makes its settings easy.

## What you can do with it

<img src="docs/images/readme/looks-en.svg" width="100%" alt="Fancy a change? Three Docks, each with its own look and apps: candy, forest and night light">

Pick a ready-made look with one click, or make one yourself. **Find match** takes the colours of your wallpaper.

<br>

<img src="docs/images/readme/glass-en.svg" width="100%" alt="Love the look of macOS? See-through: a glass Dock with coloured hills shining through">

The real glass needs macOS 26 or newer. Older Macs get a soft blur.

<br>

<img src="docs/images/readme/hover-en.svg" width="100%" alt="Pick a move: icons in a Dock that wave, tilt or glow under the mouse">

Choose what your icons do under the mouse, what happens when an app opens, and how it all moves: springy, soft, elastic or bouncing. Or nothing at all.

<br>

<img src="docs/images/readme/mark-en.svg" width="100%" alt="Which app is open? Your mark: Docks with a heart, a rainbow and a paw under the icons">

Pick a mark for open apps, or use a picture or GIF of your own. Dockiko makes it fit.

<br>

<img src="docs/images/readme/tidy-en.svg" width="100%" alt="Tidy up a messy Dock: before, 26 small icons in a jumble; after, four neat groups with thin lines between them">

You tick the apps that stay, and Dockiko puts them in order. Finder and the Trash may go anywhere. Not what you wanted? **Put back as it was.**

<br>

<img src="docs/images/readme/window-en.svg" width="100%" alt="What does it do? Just look: the window of Dockiko: pages at the left, tiles that show each movement, and the Dock at the top that plays it">

Hold the mouse on any setting and it says what it does. Click a part of the Dock at the top to change it. Changed your mind? **⌘Z** takes it back.

<details>
<summary><b>Everything it can do</b></summary>

**My Dock, a Dock of your own**
- **At the bottom, left or right**, on one screen or on all of them. It can hide by itself.
- **Themes**, glass and your own colours, see-through, round corners, shadow, and room between the icons.
- **A mark under open apps**: a soft light, a sparkle, a heart, a rainbow, dots, a line, or a picture of your own.
- **Folders** with apps in them, and folders of your Mac, such as Downloads, with the newest files first.
- **Lines, spaces and labels** between your apps.
- **Drop a file** on an app to open it, or on the Trash to throw it away.
- **A Trash that fills up**: it shows how full it is, and the mouse on it tells you the number. Right-click it to empty it; Dockiko always asks first.
- **Recent files** of an app in its right-click menu.
- **Profiles**, for example Work and Free time. They can switch by themselves, by the time or by the app you use.
- **Save your Dock or your look in a file**, to keep or to share.
- **Lock My Dock**, so nothing moves by accident.

**The Dock of your Mac**
- Size, magnification, place, faster hiding, recent apps and empty spaces, with an example before you apply it. Or a ready-made choice with one click.
- **Back to my old Dock**: Dockiko keeps a copy of your settings before it changes anything.

**Search bar**
- ⌥ Space finds apps, files and folders, does sums (`12*4+3`) and has quick actions.

**And also**
- **⌘F** finds every setting and lights it up, **⌘Z** takes back what you changed.
- **Calm mode** for older Macs: no animations and no blur.
- **A copy of your settings every day**, only on your Mac.
- **Part of a family**: with [Nuviko](https://github.com/Catelixs/Nuviko) you give your apps the same style.
- **English and Dutch.**
</details>

## Install

1. Download and open **Dockiko.dmg**, and drag **Dockiko** to **Applications**.
2. Open Dockiko. macOS says it *could not verify* Dockiko. Click **Done** (not *Move to Trash*).
3. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**. Confirm with your password or Touch ID.

That's it. You only do this once.

<details>
<summary><b>Why does macOS warn?</b></summary>

Apple only trusts apps from developers with a paid developer account who send every version to Apple. Dockiko is a free hobby project without that account. The warning does not mean something is wrong: all the code is here, so anyone can check it or build the app themselves.
</details>

<details>
<summary><b>Good to know</b></summary>

- **Dockiko does not change the colours of the Dock of your Mac.** macOS has no safe way to do that; it only works by turning off a protection of your Mac. Dockiko never does that and never asks you to. That is why it gives you a Dock of its own.
- **Two Docks?** Turn on **Hide the Dock of macOS** and only yours is left. If you quit Dockiko, the other one comes back. ⌥⌘D always shows a hidden Dock too.
- **macOS asks about Finder?** That happens once, the first time you empty the Trash from My Dock, because only Finder can do that. Dockiko uses it for nothing else.
- **Want ⌘ Space for the search bar?** Dockiko explains how to turn it off for Spotlight. It never changes that by itself.
</details>

<details>
<summary><b>Remove Dockiko</b></summary>

1. Did you change the Dock of your Mac? Choose **Back to my old Dock** first.
2. Choose **Quit Dockiko** and drag the app to the Trash.
3. Delete `~/Library/Application Support/Dockiko` and `~/Library/Caches/Dockiko` to remove your settings too.
</details>

## Privacy

**No account, no ads, no tracking, nothing is counted.** Dockiko works without internet. By itself it only asks GitHub once a day what the newest version is; you can turn that off with **Check once a day**. Like any website, GitHub sees your IP address. Your files are found on your Mac, with the index macOS already has, and your settings stay there too.

## Say hello

| | |
|---|---|
| 🐛 **Something wrong?** | [Report a problem](https://github.com/Catelixs/Dockiko/issues/new/choose) |
| 💡 **An idea?** | [Tell us](https://github.com/Catelixs/Dockiko/issues/new/choose) |
| ☕ **Like it?** | Everything is free and stays free. You can [buy us a coffee](https://ko-fi.com/catelixs), or give Dockiko a star. |

## The family

Dockiko is part of a family of small, free apps for your Mac. They share one style and work together.

| | App | What it does |
|:---:|---|---|
| <img src="docs/images/family/Nuviko.png" width="48"> | **[Nuviko](https://github.com/Catelixs/Nuviko)** | All apps of the family in one place, with their updates. |
| <img src="docs/images/family/Velieko.png" width="48"> | **[Velieko](https://github.com/Catelixs/Velieko)** | Live wallpapers: your own videos and photos, or calm moving landscapes, with a clock. |
| <img src="docs/images/family/Curviko.png" width="48"> | **[Curviko](https://github.com/Catelixs/Curviko)** | Your own cursors, trails, click effects and a little buddy that follows your mouse. |
| <img src="docs/images/family/Widiko.png" width="48"> | **[Widiko](https://github.com/Catelixs/Widiko)** | Desktop widgets you design yourself: clocks, weather, calendar, photos and more. |
| <img src="docs/images/family/Ikooniko.png" width="48"> | **[Ikooniko](https://github.com/Catelixs/Ikooniko)** | Other icons for your apps and folders, and styles for your whole Mac. |

<details>
<summary><b>For developers</b></summary>

You don't need Xcode, only the Command Line Tools (`xcode-select --install`):

```bash
git clone https://github.com/Catelixs/Dockiko.git
cd Dockiko
Scripts/test.sh             # builds and runs the self-test (never touches your real Dock)
Scripts/build-app.sh        # makes build.noindex/Dockiko.app
Scripts/make-dmg.sh         # makes dist/Dockiko.dmg and its .sha256
```

The settings of the real Dock go through the preferences macOS itself has for it (`com.apple.dock`); everything else happens in a window of Dockiko. `Scripts/make-icon.sh` draws the icon. Start with `--background` to open without a window.
</details>

## Licence

[MIT](LICENSE). Not affiliated with Apple or GitHub. The app icons in the pictures belong to their makers.
