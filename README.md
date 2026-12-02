# 尽欢 (Jinhuan) Flutter Mobile App

> **「摸鱼片刻，尽欢就好。」**
> A native-feeling, Apple iOS 26 Liquid Glass Flutter mobile client connected directly to **尽欢 (`52dmeme.com`)** and **尽欢猜词 (`kourou25/jinhuan-guess`)**.

## Highlights

- **Real Native iOS 26 Liquid Glass UI**:
  - Uses native UIKit PlatformViews (`UIGlassEffect`, `UITabBar`, `UISegmentedControl` in `ios/Runner/AppDelegate.swift`) on iOS 26+ for 120fps fluid floating tab bar morphing and optical glass capsules, with clean adaptive fallback on Android and older iOS versions.
  - Clean Apple minimalist palette (`#F2F2F7` light / `#000000` OLED dark), borderless grouped cards, hairline dividers, and custom Light + Dark + Android Adaptive App Icons derived from the official Jinhuan twin-cards emblem.
- **Direct Live Connection to `52dmeme.com`**:
  - Zero mock/demo data and zero server configuration friction — seamlessly synced with live `52dmeme.com` posts, groups, DMs, red packets, community skins, and real D币 wallet (`/api/farm/wallet`).
  - Supports **账号密码登录 (`/api/auth/password-login`)**, **邮箱密码登录**, **Linux.DO / Google / GitHub OAuth**, and **Session Cookie** sign-in.
- **4 Core Mobile Tabs (`StatefulShellRoute.indexedStack`)**:
  1. **图廊 (`Gallery`)**: Uncropped full-width single-column meme feed (with optional 2-column masonry toggle), double-tap ❤️ burst, pinch-to-zoom lightbox, Daily Timeline strip, tags/search/featured sorting, inline Like / Comment drawer / Favorite / Sticker Reactions, signature **一句回应 + `+1同感`**, live `52dmeme.com` 2-row **Emoji & Sticker Packs** (`💗/东方/B站/贴吧/飞书/小红书/微博/QQ/阿鲁/AC娘`), and all **13 official Art-Text Boost Presets** (`善`, `甚好`, `欢欢`, `妈妈`, `666`, `太地狱了`, `神！`, `挂！`, `我去~`, `大大大`, `电！！`, `不讲不讲`, `魔了`).
  2. **群聊 (`Chat & DM`)**:
     - Enters unread group chats directly at the **`以下是新消息`** unread divider (`?around=<last_read>`), tracks read progress (`POST /api/chat/groups/:id/read`), and supports loading older/newer pages.
     - **Tappable Quote/Reply Jump + Return Pill**: Tapping any quote jumps directly to the original message with highlight flash (or opens the `?around=<id>` History Context Overlay for older messages) and shows a floating Liquid Glass **`↩ 返回原处`** / **`↓ 回到最新`** pill.
     - **1-Tap Repeat Red Packet (`一键复读`)**: Repeat/passphrase red packets (`mode == 'phrase'`) include a 1-tap button on both the chat card and dialog that fetches the passphrase, sends it in chat, and opens/claims the red packet automatically.
     - Plus rich sender bubble skins, emoji reactions, boosts, `@欢欢` AI summon, `/to-post` conversion, D币 red packets with `手气王`/`手气亡` leaderboard, and Group Red Packet Bag.
  3. **猜词 (`Guess & Undercover Painter`)**:
     - **实时猜词**: 0–99% semantic similarity thermometer, Wordle per-character match boxes, deterministic 0-AI-cost literal checker, Yes/No Q&A mode, staged hints, and prediction betting.
     - **卧底画板**: Solo-vs-AI Bots & Pass-and-Play (4–6 players), hold-to-peek word card, 5:3 normalized `[0, 1]` drawing canvas with 8 seat colors, undo, bot vector sketching, and voting.
  4. **我的 & 社区装扮工坊 (`Profile & Skins Studio`)**: Full-width live D币 wallet balance, post/reply/comment stats, Theme Mode switcher, and 28+ built-in + live `/api/community-skins` WebP bubble skins with interactive preview stage.

## Project Structure

```text
lib/
├── main.dart                  # ProviderScope + MaterialApp.router
├── core/
│   ├── theme/                 # JinhuanColors, JinhuanTheme, ThemeModeNotifier
│   ├── widgets/               # Native iOS 26 LiquidGlass*, JinhuanEmojiPicker, Avatar, FancyName, BubbleSkinBox, RedPacketCard, MemeArtworkBox
│   ├── storage/               # SharedPreferences persistence (AppPreferencesNotifier)
│   ├── network/               # JinhuanApiClient (Dio + CSRF Origin) & GuessApiClient (HTTP + Presence WS)
│   └── router/                # GoRouter StatefulShellRoute + native iOS 26 UITabBar 4-tab dock
├── data/
│   ├── models/                # Immutable User, Gallery, Chat, Guess, Skin models
│   └── repositories/          # Riverpod 3.5 NotifierProviders (Session, Gallery, Chat, Guess)
└── features/
    ├── gallery/               # GalleryScreen, MemeDetailScreen, PublishMemeSheet, FoldersSheet
    ├── chat/                  # ChatHubScreen, ChatRoomScreen, DmRoomScreen, RedPacket widgets
    ├── guess/                 # GuessHubScreen, OrdinaryGuessView, UndercoverPainterView
    ├── skins/                 # SkinsStudioScreen (live preview stage + 28 built-in & live community skins)
    └── profile/               # ProfileScreen + AuthSheet
```

## Running & Testing

Requires Flutter `3.47.5` (Dart `3.13.4`).

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

## Automated Releases (GitHub Actions)

Every push to `main` and every `v*` tag runs `.github/workflows/build-release.yml` (`Analyze & Test` → `Build Android APK` universal + split-per-ABI + `Build iOS IPA (Unsigned)` → `Publish GitHub Release`).
