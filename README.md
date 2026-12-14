<p align="center">
  <img src="docs/icon/relax-icon-1024.png" width="160" alt="Relax app icon: a black cat napping under the notch">
</p>

<h1 align="center">Relax</h1>

<p align="center">
  Turn your MacBook's notch into a calm little hub, like Dynamic Island.<br>
  <a href="#한국어">한국어 설명은 아래에 있어요</a>
</p>

---

## What is Relax?

Relax lives in the black notch at the top of your MacBook screen.

- **Collapsed**, it shows one thing that matters right now: a timer counting down, a meeting in 10 minutes, a new message, or the song that is playing.
- **Hover over it**, and it opens into a small panel with your music, calendar, shelf, notes and timer.
- **No notch?** On an external monitor, Relax shows a thin virtual notch at the top center instead.

It is made to stay open all day and be read at a glance, without getting in your way.

## Features

| | |
|---|---|
| **Collapsed notch** | Shows one thing at a time, by priority: timer finished → event in 10 minutes → timer running → new message → music playing. |
| **Home** | Now playing (album art, waveform progress, play/pause, seek), today's date, the next event and the weather. |
| **Calendar** | Month view with event dots. You can add an event right in the panel, and it is saved to macOS Calendar. Drag across days to make a multi-day event. Times in the title, like "3pm meeting" or "오후 3시 회의", fill in the time for you. |
| **Shelf** | Drop files on the notch to keep them for later, or send them with AirDrop. It also keeps your recent clipboard history (it skips items that password managers mark as hidden). |
| **Memo** | A quick notepad. Links are clickable with ⌘/Ctrl-click. |
| **Timer** | A ruler-style picker. Swipe on the trackpad and it ticks past every minute with a light haptic and sound. Quick-start buttons for 5, 15 and 25 minutes. It can turn on Focus while it runs. |
| **Notifications** | Shows new messages from Slack, KakaoTalk, Messages, Mail, Teams, Discord, Telegram, LINE and WhatsApp in the notch. Click to open the conversation. |
| **Settings** | Choose which alerts appear in the notch, the accent color, how the notch opens, launch at login, virtual-notch behavior on external monitors, and the **language (System / 한국어 / English)**. |

## Requirements

- macOS 14 Sonoma or later
- A MacBook with a notch works best. Other screens get a virtual notch.
- Xcode 16 or later, to build from source

## Install

There is no signed download yet, so build it from source.

1. Clone the repository.
   ```bash
   git clone https://github.com/jobokcoder/relax.git
   cd relax
   ```
2. Open `Relax.xcodeproj` in Xcode.
3. Select the **Relax** target. Under **Signing & Capabilities**, choose your own Team.
4. Choose **Product › Archive**, or build from the command line:
   ```bash
   xcodebuild -project Relax.xcodeproj -scheme Relax -configuration Release -derivedDataPath build/DerivedData build
   ```
5. Copy the app to Applications and open it.
   ```bash
   ditto build/DerivedData/Build/Products/Release/Relax.app /Applications/Relax.app
   open /Applications/Relax.app
   ```

Relax has no Dock icon and no menu bar icon. Move your pointer to the notch to open it.

## Permissions

Relax asks for each permission only when a feature needs it. You can say no, and only that feature turns off.

| Permission | Why |
|---|---|
| **Calendars** | Shows your events, reminds you 10 minutes before, and saves events you add. |
| **Location** (about 1 km) | Shows the weather where you are. |
| **Full Disk Access** | Reads the macOS notification history to show new messages from Slack, KakaoTalk and other apps. Without it, message alerts are just skipped. |
| **Camera** | Only for the mirror, and only while it is open. Nothing is recorded. |

After you move the app (for example, into Applications), macOS may ask again. If a feature stops working, check **System Settings › Privacy & Security**.

## Language

Relax speaks Korean and English.
Open **Settings › More › Weather · Language** and choose **System**, **한국어** or **English**. "System" follows your Mac's language.

## Privacy

- Everything stays on your Mac. Relax has no account and no analytics.
- Weather comes from [Open-Meteo](https://open-meteo.com/). Relax sends only a rough location (about 1 km).
- Clipboard history skips items that password managers mark as concealed or transient.

## Project structure

```
Relax/
├─ App/          App entry and lifecycle
├─ Notch/        Notch window, shape, geometry and collapsed activities
├─ Views/        Panel tabs: Home, Shelf, Memo, Timer, Notices, Settings
├─ Calendar/     EventKit store and event drafts
├─ Music/        Now Playing reader
├─ Slack/        Notification history watcher (Slack and other chat apps)
├─ Timer/ Focus/ Weather/ Shelf/ Settings/ Design/
└─ Resources/    Fonts, Now Playing helper, Focus shortcuts
RelaxTests/      Unit tests
tools/           Sources for the Now Playing helper and Focus shortcuts
docs/            Design notes and the app icon source
```

Run the tests:

```bash
xcodebuild -project Relax.xcodeproj -scheme Relax test
```

## Credits

- [SUIT](https://github.com/sun-typeface/SUIT) font by Sun Typeface, under the SIL Open Font License (`Relax/Resources/Fonts/SUIT-OFL.txt`)
- Weather data by [Open-Meteo](https://open-meteo.com/)

---

<a id="한국어"></a>

## 한국어

**Relax**는 맥북 화면 위쪽 노치(카메라가 있는 검은 부분)를 아이폰 다이내믹 아일랜드처럼 쓰게 해 주는 앱이에요.

- **평소에는** 노치에 지금 중요한 것 하나만 보여 줘요. 타이머, 10분 뒤 일정, 새 메시지, 재생 중인 음악 같은 것들이에요.
- **마우스를 올리면** 아래로 펼쳐져서 음악, 달력, 보관함, 메모, 타이머를 쓸 수 있어요.
- **노치가 없는 모니터**에서는 화면 위 가운데에 얇은 가상 노치가 생겨요.

하루 종일 켜 두고 곁눈으로 보기 좋게 만들었어요.

### 할 수 있는 것

- **접힌 노치:** 한 번에 하나만 보여 줘요. 우선순위는 타이머 끝 → 일정 10분 전 → 타이머 진행 → 새 메시지 → 음악 순서예요.
- **홈:** 지금 재생 중인 음악(앨범 표지, 진행 막대, 재생·일시정지), 오늘 날짜, 다음 일정, 날씨를 보여 줘요.
- **달력:** 패널 안에서 바로 일정을 추가하면 맥 캘린더에 저장돼요. 날짜를 끌면 여러 날짜 일정이 만들어지고, 제목에 "오후 3시 회의"라고 쓰면 시간이 자동으로 채워져요.
- **보관함:** 파일을 노치로 끌어다 놓으면 보관하거나 AirDrop으로 보낼 수 있어요. 복사 기록도 남아요(비밀번호 관리자가 숨긴 항목은 빼요).
- **메모:** 빠르게 적는 메모장이에요.
- **타이머:** 눈금자를 트랙패드로 쓱 밀면 눈금마다 톡톡 진동과 소리가 나요. 5·15·25분 빠른 시작 버튼이 있고, 도는 동안 집중 모드를 켤 수 있어요.
- **알림:** Slack, 카카오톡, 메시지, 메일, Teams, Discord, 텔레그램, LINE, WhatsApp의 새 메시지를 노치에 띄워요. 누르면 그 대화가 열려요.
- **설정:** 노치에 띄울 알림, 강조색, 노치 여는 방식, 로그인 시 실행, 외장 모니터 가상 노치, **언어(시스템 / 한국어 / English)**를 고를 수 있어요.

### 설치

아직 서명된 설치 파일이 없어서 직접 빌드해야 해요.

1. 저장소를 받아요.
   ```bash
   git clone https://github.com/jobokcoder/relax.git
   cd relax
   ```
2. Xcode로 `Relax.xcodeproj`를 열어요.
3. **Relax** 타깃의 **Signing & Capabilities**에서 본인 Team을 골라요.
4. 빌드한 뒤 응용 프로그램 폴더로 옮겨요.
   ```bash
   xcodebuild -project Relax.xcodeproj -scheme Relax -configuration Release -derivedDataPath build/DerivedData build
   ditto build/DerivedData/Build/Products/Release/Relax.app /Applications/Relax.app
   open /Applications/Relax.app
   ```

Dock과 메뉴 막대에는 아이콘이 없어요. 노치에 마우스를 올리면 열려요.

### 권한

기능을 처음 쓸 때 필요한 권한만 물어봐요. 거절하면 그 기능만 꺼져요.

- **캘린더:** 일정 보기, 10분 전 알림, 일정 추가
- **위치(약 1km):** 날씨
- **전체 디스크 접근:** 맥 알림 기록을 읽어 메시지 알림을 띄우는 데 필요해요. 없으면 메시지 알림만 빠져요.
- **카메라:** 거울을 켤 때만 써요. 녹화하지 않아요.

앱 위치를 옮기면 권한을 다시 물을 수 있어요. 기능이 안 되면 **시스템 설정 › 개인정보 보호 및 보안**을 확인해 주세요.

### 언어

**설정 › 더 보기 › 날씨 · 언어**에서 **시스템**, **한국어**, **English** 중에 고를 수 있어요. "시스템"을 고르면 맥 언어를 따라가요.

### 개인정보

- 모든 데이터는 내 맥에만 있어요. 계정도, 사용 통계 수집도 없어요.
- 날씨는 [Open-Meteo](https://open-meteo.com/)에서 받아요. 대략적인 위치(약 1km)만 보내요.
