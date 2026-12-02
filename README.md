# 尽欢 (Jinhuan) Flutter Mobile App

> **「摸鱼片刻，尽欢就好。」**
> A full-featured, mobile-first Flutter client for the open-source **Jinhuan (尽欢)** community (`kourou25/jinhuan`) and **Jinhuan Guess** (`kourou25/jinhuan-guess`).

## Highlights

- **Authentic Brand Design System (`Jinhuan_Brand_Kit_v1`)**:
  - **Warm Paper Light** (`#F7F6F0` ivory paper + `#172D25` deep pine ink + `#1F6B4F` pine primary + `#B7CE78` apple accent) and **Deep Forest Dark** (`#14261F` / `#1D3329`).
  - **28+ Built-in & Community Chat Bubble Skins** (`BubbleSkinBox`), 5-tier badge avatar rings (`JinhuanAvatar`), rainbow fancy usernames & custom titles (`FancyNameText`), coral-gold hand-drawn Red Packets (`#F29A85` + `#663F37` hard comic shadow), and pixel-wood Fish Valley styling (`#F2E2BF` / `#5A361F`).
  - **One-Tap Boss Key (老板键)**: Instantly overlays a discreet "飞书项目周报 / 工作文档" screen across any route; double-tap or tap the subtle top-right `v2.4` badge to return.
- **5 Core Mobile Tabs (`StatefulShellRoute.indexedStack`)**:
  1. **图廊 (`Gallery`)**: 2-column masonry / single-column editorial switch, Daily Timeline strip, tags/search/featured sorting, spoiler Gaussian blur reveal, likes, up to 5 emoji reactions, signature **一句回应 + `+1同感`**, comments, folders (收藏夹), and post composer.
  2. **聊一聊 (`Chat & DM`)**: Group chat (`迷友群` pinned w/ unread count, `@我`, anonymous groups) & 1-on-1 DMs, rich sender bubble skins, quote replies, emoji reactions, boosts, `@欢欢` AI summon, `/to-post` chat-to-gallery conversion, sticker picker, and interactive **D币 / 口令 Red Packets** with `手气王`/`手气亡` settlement + Group Red Packet Bag.
  3. **猜词 (`Guess & Undercover Painter`)**:
     - **普通猜词**: 0–99% semantic similarity thermometer, Wordle character match boxes, deterministic 0-AI-cost literal checker (`有X字吗`, `第N个字是X吗`, `substring("X")`), Yes/No Q&A mode, halfway random letter reveal, staged hints, parimutuel prediction betting (`押TA`), 30% D币 luckybag, and isolated sidebar chat.
     - **卧底画家**: Solo-vs-AI Bots & Pass-and-Play (4–6 players, 1–2 spies, optional blank), privacy hold-to-peek word card, **5:3 normalized `[0, 1]` drawing canvas** with 8 fixed seat colors, brush size 1–12, undo, bot vector sketching, and 20s voting + runoff + Round ≥ 4 elimination.
  4. **鱼鱼谷 (`Fish Valley`)**: Cozy pixel-wood island with 4h=1 island day, 4 seasons & weather bonuses, `1,000,000 D币` welcome gift, 9 seasonal crops + watering/harvesting, 5 barn animals, fishing pier (8 species), 30-floor mine explorer (8 ores + bombs + tool upgrades), 16 crafting recipes, dynamic fluctuating market & B26 warehouse, idle butler, and neighbor island visits/guard battles.
  5. **我的 & 社区装扮工坊 (`Profile & Skins Studio`)**: Live interactive chat bubble preview stage, skin unlock/equip synced to Chat & Profile, custom title/rainbow name/accessories editor, Theme Mode switcher, Boss Key toggle, and **Demo vs Live Server** connector.

## Dual-Mode Architecture (Offline Demo + Live Server)

- **Zero-Config Demo Mode (Default)**: Ships with a rich Chinese demo dataset so every screen, interaction, Red Packet, Guess round, Undercover Painter canvas, and Fish Valley action works immediately offline with zero backend setup.
- **Live Server Mode**: Open **我的 (Profile) → 服务器连接**, toggle **连接自建/线上站点 (Live)**, enter your `jinhuan` main URL (e.g. `https://52dmeme.com` or `http://127.0.0.1:8787`) and `jinhuan-guess` URL (e.g. `http://127.0.0.1:8799`), and authenticate via **Linux.DO OAuth**, **Dev Login (`/auth/dev`)**, **Email Login**, or **manual `sid` Cookie**. Mutating requests automatically inject `Origin` and `Content-Type: application/json` to satisfy server `sameOrigin` CSRF checks.

## Project Structure

```text
lib/
├── main.dart                  # ProviderScope + MaterialApp.router + BossKeyOverlay
├── core/
│   ├── theme/                 # JinhuanColors, JinhuanTheme, ThemeMode & BossKey providers
│   ├── widgets/               # Brand SVG, Avatar, FancyName, BubbleSkinBox, RedPacketCard, MemeArtworkBox, BossKeyOverlay
│   ├── storage/               # SharedPreferences persistence (AppPreferencesNotifier)
│   ├── network/               # JinhuanApiClient (Dio + CSRF Origin) & GuessApiClient (HTTP + Presence WS)
│   └── router/                # GoRouter StatefulShellRoute + frosted mobile bottom nav
├── data/
│   ├── models/                # Immutable User, Gallery, Chat, Guess, FishValley, Skin models
│   ├── mock_data/             # Curated Chinese DemoSeed & bot drawing stroke library
│   └── repositories/          # Riverpod 3.5 NotifierProviders (Session, Gallery, Chat, Guess, FishValley)
└── features/
    ├── gallery/               # GalleryScreen, MemeDetailScreen, PublishMemeSheet, FoldersSheet
    ├── chat/                  # ChatHubScreen, ChatRoomScreen, DmRoomScreen, RedPacket widgets
    ├── guess/                 # GuessHubScreen, OrdinaryGuessView, UndercoverPainterView
    ├── fish_valley/           # FishValleyScreen + Farm/Barn, Fishing/Mine, Craft/Market, Butler/Neighbors tabs
    ├── skins/                 # SkinsStudioScreen (live stage + 28 built-in & community skins)
    └── profile/               # ProfileScreen + 4-tab AuthSheet
```

## Running & Testing

Requires Flutter `3.47+` (Dart `3.13+`).

```bash
# Install dependencies
flutter pub get

# Static analysis
flutter analyze

# Run unit & widget tests
flutter test

# Run on Web (Chrome), macOS, iOS Simulator, or Android Emulator
flutter run -d chrome
flutter run -d macos
```
