# PressCut

**PressCut** is an extensible, local-first editorial video cut-editor built with **React, Vite, Remotion Player, and Express**.  
Designed for current-affairs, geopolitics, and documentary YouTube creators who want **clean Swiss-editorial motion graphics** (inspired by *The Economist*, *Vox*, and *Lemmino*) without AI slop — combined with direct interactive timeline cut-editing.

## Features
- **Live Editorial Cut-Editor UI (`src/editor/`):**
  - Embedded `@remotion/player` for real-time 9:16 Shorts & 16:9 Long-form preview
  - Interactive multi-track timeline (click-to-seek ruler, add/duplicate/delete/reorder cuts)
  - Clip Inspector: adjust clip duration & gap frames, split rhythmic subtitle chunks with `Enter`, toggle `full_broll` vs `overlay`, upload B-roll images/videos or voiceover audio directly
  - One-click **Save** (`projects/*.json`) & **Render MP4** (`out/*.mp4`)
- **Plugin-Style Scene Registry (`src/scenes/registry.ts`):**
  - Add any custom React/SVG motion-graphic scene in 1 entry and it automatically appears in both the Editor Inspector and Remotion CLI renderer.
- **Swiss Editorial Design System (`src/design/`):**
  - `Noto Serif KR` + `Noto Sans KR` + `IBM Plex Mono`, 0px corners, `1px` hairlines, borderless documentary subtitles, and single/multi-cut/triptych B-roll layouts.
- **Flexible Voice Pipeline (`scripts/generate_tts.py`):**
  - Supports **ElevenLabs** (`ELEVENLABS_API_KEY`), free **edge-tts** fallback, and `--keep-existing` to drop in your own recorded voiceover `.mp3`/`.wav` files.

## Quick Start

### Option A: Native macOS App (Swift 6 + SwiftUI + AVFoundation)
```bash
cd macos
swift run
# Or open directly in Xcode:
open Package.swift
```
- Native Apple Silicon hardware H.264 MP4 export (`AVAssetWriter` + `AVMutableComposition`)
- Shortcuts: `Space` (Play/Pause), `←` / `→` (Frame Step), `⌘S` (Save)
- Shares the exact same `projects/*.json` and `public/` media folders as the web studio.

### Option B: Web Studio (React + Remotion Player)
```bash
npm install
npm run dev
```

- Editor UI: `http://localhost:5173`
- Local API: `http://localhost:4100`

### Optional: ElevenLabs TTS
```bash
cp .env.example .env
# Add ELEVENLABS_API_KEY in .env
```

## Extending PressCut

1. **Add a new visual scene:**
   Create a React component in `src/scenes/` accepting `{ localFrame, clip }` and register it in `src/scenes/registry.ts`.
2. **Switch 9:16 Shorts ↔ 16:9 Long-form:**
   Click the aspect-ratio toggle in the top toolbar — layouts and subtitle margins adapt automatically.
3. **Custom B-roll (Single, Rapid Cuts, or 3-Panel Triptych):**
   Upload images or `.mp4` clips in the Inspector, or configure `broll.cuts` / `broll.layout: "triptych"` in `projects/<id>.json`.

## AI Agent Control Bridge (`127.0.0.1:4199`)

`PressCutMac` is designed for **Human-in-the-Loop AI video editing**:
- **Live JSON Hot-Reload:** Edit `projects/*.json` from any AI coding agent and the open macOS window updates within 0.5s (with automatic `⌘Z` undo protection).
- **Localhost HTTP Bridge (`127.0.0.1:4199`, loopback-only):**
  - `GET /state` — Inspect live timeline, playhead frame, and selected clip
  - `GET /capture?frame=120` — Capture a live PNG preview of any frame for AI visual QA
  - `POST /seek` — `{"frame": 120}`
  - `POST /split` — `{"frame": 150}` (blade split at frame)
  - `POST /clip/update` — `{"id": "clip_01", "mode": "full_broll", "chunks": ["짧은 자막 1", "짧은 자막 2"]}`
  - `POST /clip/add` / `POST /clip/delete` / `POST /undo` / `POST /save`

All AI mutations push onto the app's 50-step **Undo stack**, so pressing `⌘Z` instantly reverts any AI edit.

## Project Structure
```text
presscut/
├── server/index.ts               # Local Express API (projects, uploads, MP4 render)
├── src/
│   ├── types/project.ts          # Timeline schema & deterministic frame recalculator
│   ├── design/                   # Swiss editorial tokens & UI primitives
│   ├── scenes/                   # Extensible scene registry + built-in scenes
│   ├── remotion/                 # Shared Remotion composition (Player + CLI)
│   └── editor/                   # Interactive NLE UI (App, Timeline, Inspector)
├── scripts/generate_tts.py       # ElevenLabs / edge-tts / local audio sync
└── projects/shorts_01.json       # Sample editorial Shorts project
```
