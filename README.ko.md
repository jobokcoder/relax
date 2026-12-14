<div align="center">

<img src="docs/images/icon-256.png" width="128" alt="Relax 앱 아이콘: 노치 아래에서 낮잠 자는 검은 고양이">

# Relax

**맥북 노치를 차분한 작은 허브로.**

음악, 달력, 타이머, 파일, 메신저 알림을 카메라 자리에서 바로 봐요.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-5-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF)
![Languages](https://img.shields.io/badge/languages-English%20%7C%20Korean-8a6650)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![Release](https://img.shields.io/github/v/release/jobokcoder/relax)](https://github.com/jobokcoder/relax/releases/latest)

[English](README.md) · **한국어**

<img src="docs/images/hero-calendar.png" width="820" alt="노치 아래로 펼쳐진 Relax 패널과 한 달 달력">

</div>

## 왜 Relax인가요?

노치는 그냥 비어 있는 자리예요. Relax는 이 자리를 쓸모 있게 바꾸지만, 눈길을 빼앗지 않아요.

- **한 번에 하나만:** 접힌 노치에는 지금 중요한 것 하나만 보여요.
- **올리면 열려요:** 노치에 마우스를 올리면 패널이 내려오고, 떠나면 다시 접혀요.
- **하루 종일 켜 두기 좋게:** 한눈에 읽히는 글자, 어두운 패널, Dock 아이콘 없음.

<div align="center">
<img src="docs/images/collapsed-notch.png" width="820" alt="새 카카오톡 메시지를 보여 주는 접힌 노치">
</div>

## 기능

### 🔔 접힌 노치
우선순위대로 하나만 보여 줘요.

1. 타이머 끝
2. 일정 10분 전
3. 타이머 진행 중
4. 새 메신저 메시지
5. 음악 재생 중

### 🏠 홈
- **지금 재생 중:** 앨범 표지, 파형 진행 막대, 재생·일시정지, 위치 옮기기
- **오늘:** 날짜, 다음 일정, 날씨

### 📅 달력
- 일정이 있는 날에 점이 찍힌 한 달 달력
- 패널에서 바로 일정을 추가하면 맥 캘린더에 저장돼요.
- 날짜를 끌면 여러 날짜에 걸친 일정이 만들어져요.
- 제목에 `오후 3시 회의`나 `3pm standup`처럼 시간을 쓰면 시간이 자동으로 채워져요.

### 🗂 보관함
- 파일을 노치로 끌어다 놓으면 잠시 보관하거나 AirDrop으로 보낼 수 있어요.
- 최근 복사 기록이 남아요. 비밀번호 관리자가 숨김 표시한 항목은 저장하지 않아요.

### 📝 메모
빠르게 적는 메모장이에요. 링크는 ⌘ 또는 Ctrl을 누른 채 클릭하면 열려요.

### ⏱ 타이머
- 두 손가락으로 밀어 고르는 눈금자예요. 1분 눈금을 지날 때마다 가벼운 진동과 소리가 나요.
- 5분, 15분, 25분 빠른 시작
- 도는 동안 집중 모드를 켤 수 있어요.

### 💬 메신저 알림
Slack, 카카오톡, 메시지, 메일, Teams, Discord, 텔레그램, LINE, WhatsApp. 알림을 누르면 그 대화가 열려요.

### ⚙️ 설정
노치에 띄울 알림, 강조색, 노치 여는 방식, 로그인 시 실행, 외장 모니터 가상 노치, 언어를 고를 수 있어요.

## 필요 조건

| | |
|---|---|
| **macOS** | 14 Sonoma 이상 |
| **Mac** | 노치가 있는 맥북에서 가장 잘 어울려요. 다른 화면에는 얇은 가상 노치가 생겨요. |
| **빌드** | Xcode 16 이상 |

## 설치

### 내려받기

1. [최신 릴리즈](https://github.com/jobokcoder/relax/releases/latest)에서 `Relax-x.y.z-macOS.zip`을 받아요.
2. 압축을 풀고 **Relax.app**을 **응용 프로그램** 폴더로 옮겨요.
3. Relax를 열어요. Apple 공증을 받지 않은 앱이라 처음에는 맥이 막아요.
4. **시스템 설정 › 개인정보 보호 및 보안**에서 아래로 내려 **그래도 열기**를 눌러요.

> [!NOTE]
> 릴리즈 빌드는 임시 서명(ad-hoc)이에요. 새 버전으로 바꿀 때마다 권한을 다시 물을 수 있어요.

### 직접 빌드

```bash
git clone https://github.com/jobokcoder/relax.git
cd relax
open Relax.xcodeproj
```

1. Xcode에서 **Relax** 타깃을 골라요.
2. 원하면 **Signing & Capabilities**에서 본인 Team을 골라요. Team이 없으면 내 맥에서만 도는 서명으로 빌드돼요.
3. 빌드하고 설치해요.

```bash
xcodebuild -project Relax.xcodeproj -scheme Relax -configuration Release -derivedDataPath build/DerivedData build
ditto build/DerivedData/Build/Products/Release/Relax.app /Applications/Relax.app
open /Applications/Relax.app
```

> [!TIP]
> Dock과 메뉴 막대에는 아이콘이 없어요. 노치에 마우스를 올리면 열려요.

## 권한

기능에 필요할 때만 권한을 물어봐요. 거절하면 그 기능만 꺼져요.

처음 켜면 노치에서 설정 패널이 내려오고 로고 고양이가 손을 흔들어요. 권한을 한 단계씩 같이 켜요. 어느 단계든 건너뛸 수 있어요. 다시 열려면 **설정 › 더 보기 › 처음 설정 다시 보기**를 누르세요.

| 권한 | 쓰는 곳 |
|---|---|
| **캘린더** | 일정 보기, 10분 전 알림, 일정 추가 |
| **위치** (약 1km) | 지금 있는 곳의 날씨 |
| **전체 디스크 접근** | 메신저 알림을 띄우려고 맥 알림 기록을 읽어요 |

> [!NOTE]
> 앱 위치를 옮기면 권한을 다시 물을 수 있어요. 기능이 안 되면 **시스템 설정 › 개인정보 보호 및 보안**을 확인해 주세요.

## 언어

한국어와 영어를 지원해요.
**설정 › 더 보기 › 날씨 · 언어**에서 **시스템**, **한국어**, **English** 중에 고르면 바로 바뀌어요.

## 개인정보

- 모든 데이터는 내 맥에만 있어요. 계정도, 사용 통계 수집도 없어요.
- 날씨는 [Open-Meteo](https://open-meteo.com/)에서 받아요. 대략적인 위치(약 1km)만 보내요.

## 자주 묻는 질문

<details>
<summary><b>메신저 알림이 안 떠요.</b></summary>

Relax는 맥 알림 기록을 읽어요. **시스템 설정 › 개인정보 보호 및 보안**에서 Relax에 **전체 디스크 접근** 권한을 주세요. 그다음 **설정 › 알림 앱**에서 그 앱이 켜져 있는지 확인해 주세요.
</details>

<details>
<summary><b>음악 카드에 재생 중인 음악이 없다고 나와요.</b></summary>

Relax는 시스템의 "지금 재생 중" 정보를 읽어요. 음악, Spotify, 브라우저처럼 "지금 재생 중"에 정보를 보내는 앱에서 재생해 주세요.
</details>

<details>
<summary><b>노치가 없는 외장 모니터를 써요.</b></summary>

그 화면 위 가운데에 얇은 가상 노치가 생겨요. 숨기려면 **설정 › 노치 없는 화면 › 숨김**을 고르세요.
</details>

## 개발

폴더 구조와 테스트 방법은 [영어 README의 Development](README.md#development)를 보세요.

```bash
xcodebuild -project Relax.xcodeproj -scheme Relax test
```

## 기여

버그 제보와 PR을 환영해요. 큰 변경은 먼저 이슈로 이야기해 주세요.

## 고마운 것들

- [SUIT](https://github.com/sun-typeface/SUIT) 글꼴 (Sun Typeface, SIL Open Font License)
- 날씨 데이터 [Open-Meteo](https://open-meteo.com/)

## 라이선스

[MIT 라이선스](LICENSE)로 배포해요.
