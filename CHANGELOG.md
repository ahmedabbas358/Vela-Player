# Changelog

## [2026.1.0] — 2026-12-27
### Major Transformation Release — Complete Re-Engineering & Free Open Edition
- **Versioning**: Adopted calendar-first unified versioning (`YYYY.MINOR.PATCH`) starting with **`2026.1.0+1`** across Flutter, all monorepo packages, backend, Windows, macOS, iOS, Linux, and Web.
- **Zero Subscriptions**: Completely removed all billing, paywalls, premium tiers, upgrade sheets, and backend billing routes. Every feature is 100% free and unlocked.
- **New Brand Identity**: Designed and deployed a custom Vela Player sail-prism play logo with dynamic cyan/gold subtitle bars across Android, iOS, macOS, Windows, Web, and in-app UI.
- **Signature Feature — Character-Adaptive Subtitles**:
  - Real CIE-L\*a\*b\* K-Means pixel pigment extraction from imported images **or live playing video frames (`player.screenshot()`)**.
  - Heterochromia (dual eye color) detection, 6 color derivation strategies (Eye, Hair, Eye+Hair Blend, Dominant, Custom, Adaptive Contrast), per-character font/size/weight/italic/outline/background/animation, aliases, Lock/Unlock, Merge/Split profiles, JSON pack import/export.
  - Persistent `CharacterRepository` wired live into `SubtitleOverlay` with confidence-threshold gating.
- **Subtitle Styling, Fonts & Smart Adaptation Studio**:
  - 11 built-in presets + custom preset saving/deletion, 19 Arabic/Latin fonts, HSV/Hex color picker with WCAG contrast readout, gradient text, multi-layer outlines, glow/shadow, 5 background modes (incl. Glass Blur).
  - Readability Guard (WCAG AA/AAA), adaptive scrim, per-line BiDi RTL/LTR, smart line balancing, HUD dodging, normalized draggable placement.
- **Subtitle Core Engine**:
  - Smart encoding decoder (`UTF-8`/BOM, `UTF-16 LE/BE`, **`Windows-1256` Arabic**, `Windows-1251`, `Windows-1252`).
  - Zero-dependency `ZIP`/`GZIP` archive extractor & MicroDVD `.sub` parser.
  - Styled `ASS` exporter preserving font, colors, outlines & per-speaker styles; fixed `SubtitleHealthEvaluator` false positive on `?`.
  - Unified Riverpod `SubtitleWorkspaceNotifier` with Undo/Redo, cue editor (add/edit/split/merge/delete), FPS drift conversion, 2-point anchor sync.
- **Multi-Provider Subtitle Discovery (13 Sites & Portals)**:
  - No-key APIs (`OpenSubtitles Stremio v3`, `Gestdown/Addic7ed`), optional BYO-key APIs (`OpenSubtitles REST v1` + MovieHash, `SubDL`, `SubSource`, `Wyzie`, `Jimaku.cc`, custom Stremio addon), and direct web portals (`Subf2m`, `YIFY/YTS`, `Podnapisi`, `Kitsunekko`, `TVsubtitles`).
  - Per-provider enable/disable controls and noisy filename parser.
- **Multilingual Translation Engine (35 Languages)**:
  - `SubtitleTranslatorService` supporting `Auto`, `Google Neural`, `MyMemory`, `LibreTranslate`, `Lingva`, `Gemini AI`, `OpenAI/Groq/Ollama`, and `DeepL`.
  - Preserves timestamps & inline HTML/ASS tags, Glossary locking, caching, retry/fallback, Arabic punctuation polish, Dual Subtitles, and quality report (0–100%).
- **Professional Media Player Upgrades**:
  - Real `libmpv` audio filter chains (200% boost preamp + `alimiter`, `dynaudnorm` Night Mode, 10-band EQ), real `audio-delay`, dynamic `hwdec` switching.
  - Dynamic video rotation (0°–270°), Sleep Timer, Loop mode, horizontal swipe seek + configurable gestures, keyboard shortcuts, companion subtitle auto-load, resume progress, real telemetry HUD.
- **UI/UX & Platform Polish**:
  - Dark obsidian cinema theme + Light theme parity, RTL/LTR toggle, first-launch Onboarding Sheet, persisted Library & Playlists, real HTTP Download Manager, full JSON Backup export, cleaned all `luma_sub` identifiers across iOS/macOS/Windows/Linux/Web.
  - Optional Whisper-compatible `SpeechToSubtitleService` endpoint client.
- **CI/CD**: Fixed `ci.yml` and `release.yml` for `v2026.1.0` multi-platform builds (Android Universal + Split ABIs + Google Play AAB, iOS Runner bundle, SHA-256 checksums).
