<div align="center">

<img src="docs/images/icon-256.png" width="128" alt="Relax app icon: a black cat napping under the notch">

# Relax

**Your MacBook notch, turned into a calm little hub.**

Music, calendar, timer, files and chat alerts, right where the camera is.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-5-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF)
![Languages](https://img.shields.io/badge/languages-English%20%7C%20Korean-8a6650)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![Release](https://img.shields.io/github/v/release/jobokcoder/relax)](https://github.com/jobokcoder/relax/releases/latest)

**English** · [한국어](README.ko.md)

<img src="docs/images/hero-calendar.png" width="820" alt="Relax panel open under the notch, showing a month calendar">

</div>

## Why Relax?

The notch is dead space. Relax makes it useful without asking for attention.

- **One thing at a time.** The collapsed notch shows only what matters now.
- **Hover to open.** Move the pointer to the notch and the panel drops down. Move away and it hides.
- **Made to stay on all day.** Glanceable type, a dark panel and no Dock icon.

<div align="center">
<img src="docs/images/collapsed-notch.png" width="820" alt="Collapsed notch showing a new KakaoTalk message">
</div>

## Features

### 🔔 Collapsed notch
Shows one item, by priority:

1. Timer finished
2. Event in 10 minutes
3. Timer running
4. New chat message
5. Music playing

### 🏠 Home
- **Now playing:** album art, a waveform progress bar, play/pause and seek
- **Today:** the date, your next event and the weather

### 📅 Calendar
- A month view with a dot for each event
- Add an event right in the panel. It is saved to macOS Calendar.
- Drag across days to make a multi-day event.
- Type a time in the title, like `3pm standup` or `오후 3시 회의`, and the time fills in for you.

### 🗂 Shelf
- Drop files on the notch to keep them for later, or send them with AirDrop.
- Recent clipboard history. Items that password managers mark as hidden are never saved.

### 📝 Notes
A quick notepad. ⌘-click or Ctrl-click a link to open it.

### ⏱ Timer
- A ruler picker that you swipe with two fingers. It ticks past each minute with a light haptic and sound.
- Quick start: 5, 15 and 25 minutes
- Optionally turns on Focus while it runs.

### 💬 Chat alerts
Slack, KakaoTalk, Messages, Mail, Teams, Discord, Telegram, LINE and WhatsApp. Click an alert to open that conversation.

### ⚙️ Settings
Choose which alerts show in the notch, the accent color, how the notch opens, launch at login, the virtual notch for external monitors, and the language.

## Requirements

| | |
|---|---|
| **macOS** | 14 Sonoma or later |
| **Mac** | A MacBook with a notch works best. Other screens get a thin virtual notch. |
| **Build** | Xcode 16 or later |

## Installation

### Download

1. Download `Relax-x.y.z-macOS.zip` from the [latest release](https://github.com/jobokcoder/relax/releases/latest).
2. Unzip it and move **Relax.app** to **Applications**.
3. Open Relax. macOS blocks it the first time, because the app is not notarized by Apple.
4. Go to **System Settings › Privacy & Security**, scroll down, and click **Open Anyway**.

> [!NOTE]
> Release builds are ad-hoc signed. After each update, macOS can ask for permissions again.

### Build from source

```bash
git clone https://github.com/jobokcoder/relax.git
cd relax
open Relax.xcodeproj
```

1. In Xcode, select the **Relax** target.
2. Optional: open **Signing & Capabilities** and choose your own Team. Without a Team, Xcode signs the app to run only on your Mac.
3. Build and install:

```bash
xcodebuild -project Relax.xcodeproj -scheme Relax -configuration Release -derivedDataPath build/DerivedData build
ditto build/DerivedData/Build/Products/Release/Relax.app /Applications/Relax.app
open /Applications/Relax.app
```

> [!TIP]
> Relax has no Dock icon and no menu bar icon. Move your pointer to the notch to open it.

## Permissions

Relax asks for a permission only when a feature needs it. If you say no, only that feature turns off.

On first launch, a setup panel drops down from the notch, and the logo cat waves hello. It walks you through each permission one step at a time. You can skip any step. To open it again, go to **Settings › More › Run Setup Again**.

| Permission | Used for |
|---|---|
| **Calendars** | Showing events, the 10-minute reminder and adding events |
| **Location** (about 1 km) | Local weather |
| **Full Disk Access** | Reading the macOS notification history for chat alerts |

> [!NOTE]
> If you move the app, macOS can ask again. If a feature stops working, check **System Settings › Privacy & Security**.

## Language

Relax supports English and Korean.
Go to **Settings › More › Weather · Language** and choose **System**, **한국어** or **English**. The change applies at once.

## Privacy

- Your data stays on your Mac. There is no account and no analytics.
- Weather comes from [Open-Meteo](https://open-meteo.com/). Relax sends only a rough location (about 1 km).

## FAQ

<details>
<summary><b>Chat alerts do not show up.</b></summary>

Relax reads the macOS notification history. Give Relax **Full Disk Access** in **System Settings › Privacy & Security**. Then make sure the app is turned on in **Settings › Alert Apps**.
</details>

<details>
<summary><b>The music card says nothing is playing.</b></summary>

Relax reads what the system "Now Playing" shows. Start playback in an app that reports to Now Playing, such as Music, Spotify or a browser.
</details>

<details>
<summary><b>I use an external monitor without a notch.</b></summary>

Relax shows a thin virtual notch at the top center of that screen. To hide it there, go to **Settings › Screens Without a Notch › Hidden**.
</details>

## Development

```
Relax/
├── App/        App entry and lifecycle
├── Notch/      Notch window, shape and collapsed activities
├── Views/      Panel tabs: Home, Shelf, Notes, Timer, Alerts, Settings
├── Calendar/   EventKit store and event drafts
├── Music/      Now Playing reader
├── Slack/      Notification history watcher for chat apps
├── Timer/  Focus/  Weather/  Shelf/  Settings/  Design/
└── Resources/  Fonts, Now Playing helper, Focus shortcuts
RelaxTests/     Unit tests
tools/          Sources for the Now Playing helper and Focus shortcuts
docs/           Icon source and images
```

Run the tests:

```bash
xcodebuild -project Relax.xcodeproj -scheme Relax test
```

Strings live in `Relax/Localizable.xcstrings`. Korean is the source language. A test fails if a key has no English value.

## Contributing

Bug reports and pull requests are welcome. For larger changes, please open an issue first.

## Acknowledgements

- [SUIT](https://github.com/sun-typeface/SUIT) by Sun Typeface, under the SIL Open Font License
- Weather data by [Open-Meteo](https://open-meteo.com/)

## License

Relax is released under the [MIT License](LICENSE).
