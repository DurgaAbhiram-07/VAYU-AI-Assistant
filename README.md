# V.A.Y.U. — Virtual Assistant for Your Universe

> A multimodal Flutter AI personal assistant for Android featuring an interactive 60fps **Arc Reactor Orb**, bilingual **Voice & Wake-Word** controls (English / Telugu / Tenglish), **Gemini AI** function calling for native Android automation, an integrated **AI Image Studio**, **Supabase** cloud sync, and **Amund** OpenTelemetry observability.

![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-%3E%3D3.3.0-0175C2?logo=dart&logoColor=white)
![Gemini](https://img.shields.io/badge/AI-Google%20Gemini-8E75B2?logo=google&logoColor=white)
![Supabase](https://img.shields.io/badge/Backend-Supabase-3ECF8E?logo=supabase&logoColor=white)
![OpenTelemetry](https://img.shields.io/badge/Observability-Amund%20OTLP-F5A623)
[![Vercel](https://img.shields.io/badge/Live%20Demo-Vercel-000000?logo=vercel&logoColor=white)](https://vayu-ai-assistant.vercel.app)

### Live Web App
- **Production URL:** https://vayu-ai-assistant.vercel.app
- **Direct Deployment URL:** https://vayu-ai-assistant-m3zctieej-abhiram-3341.vercel.app

---

## Table of Contents

- [Features](#features)
- [Repository Structure](#repository-structure)
- [Tech Stack](#tech-stack)
- [Getting Started](#getting-started)
  - [1. Prerequisites](#1-prerequisites)
  - [2. Configure Environment Variables](#2-configure-environment-variables)
  - [3. Supabase Setup (Auth, Sync & Edge Functions)](#3-supabase-setup-auth-sync--edge-functions)
  - [4. Run & Build](#4-run--build)
- [Testing & Verification](#testing--verification)
- [Observability (Amund OTLP)](#observability-amund-otlp)

---

## Features

### 1. Interactive 60fps AI Orb & Adaptive UI
- **CustomPainter Arc Reactor (`VayuOrb`)**: Smooth animated states for `ready`, `listening`, `thinking`, and `speaking`, paired with live microphone waveform feedback (`AudioWaveform`).
- **Dual Themes**: Crisp Light Mode (default) and Obsidian Dark Mode via `VayuTheme`.
- **Dashboard & Chat Workspace**: Quick prompts, active countdown timer pill, flashlight status, recent session resume, and Markdown-rendered responses (`flutter_markdown`).

### 2. Multimodal Gemini AI (`GeminiService`)
- **Turbo & Smart Profiles**: Automatic model fallback across `gemini-flash-lite-latest`, `gemini-3.1-flash-lite-preview`, `gemini-flash-latest`, and `gemini-3-flash-preview`.
- **Streaming & Regeneration**: Live streaming replies (`GeminiStreamUpdate`) and response regeneration without duplicating conversation turns.
- **Optical Scan (Vision)**: Capture with camera or pick from gallery (`image_picker`) for visual Q&A and object/text analysis.
- **Optional Proxy Mode**: Supports routing requests through the Supabase `chat-proxy` Edge Function (`USE_CHAT_PROXY=true`) when authenticated.

### 3. Hands-Free Voice & Wake Word (`VoiceService`)
- **Wake-Word Detection**: Continuous listening mode supporting wake phrases and inline commands (e.g., *"Hey Vayu, turn on flashlight"*).
- **Bilingual Voice I/O**: `speech_to_text` + `flutter_tts` with selectable voice modes (`autoEnIn`, `telugu`, `englishUs`) and adjustable speech rate and pitch.

### 4. Native Android Device Actions & Productivity
Gemini function calling + fast local command routing for instant execution:

| Category | Supported Tool Calls |
| :--- | :--- |
| **Device Controls** | `toggle_flashlight`, `open_system_setting` |
| **App Launcher** | `open_app` (YouTube, YouTube Music, WhatsApp, Instagram, Spotify, Chrome, Maps, Calculator, Gmail, Clock, Calendar, Messages, Play Store) |
| **Time & Schedule** | `set_alarm`, `start_timer`, `create_calendar_event` |
| **Media & Comms** | `play_or_search_media`, `send_message_to_contact`, `call_contact` |
| **Memory & Notes** | `remember_fact` (`MemoryService`), `add_note_or_reminder`, `list_notes` (`ProductivityService`) |

### 5. AI Image Studio (`lib/features/image_studio/`)
Built-in creative suite with 5 tabs:
- **Create** — Text-to-image generation with model selection and negative prompts
- **Edit** — Image-to-image editing and mask inpainting
- **Enhance** — Detail enhancement and upscaling
- **Background** — Background removal / cutout studio
- **My Creations** — Generation history, caching, and sharing (`cached_network_image`, `share_plus`)

Supports **AI Horde Free (No Billing)** out of the box, plus optional free/cloud providers (Cloudflare Workers AI, Hugging Face, Pollinations) orchestrated via Supabase Edge Functions.

### 6. Authentication & Cloud Sync (`AuthService`, `HistoryService`, `MemoryService`)
- **Supabase Auth**: Email/password sign-up and sign-in with email validation and Android deep-link verification (`vayu://auth-callback`).
- **Offline-First + Cloud Sync**: Chat history, long-term user memories (`user_memories`), and notes/reminders persist locally via `shared_preferences` and sync to Supabase when signed in.

---

## Repository Structure

```text
V.A.Y.U/
├── vayu_flutter/                   # Primary Flutter application (v1.1.0+2)
│   ├── lib/
│   │   ├── main.dart               # App entry point, auth routing, theme & lifecycle
│   │   ├── features/
│   │   │   └── image_studio/       # AI Image Studio (controllers, models, providers, tabs)
│   │   ├── models/                 # ChatMessage, ChatSession
│   │   ├── screens/                # WelcomeScreen, AuthScreen, HomeScreen
│   │   ├── services/               # Gemini, Voice, DeviceAction, Auth, Memory, Productivity, History, Quota, AmundTrace
│   │   ├── theme/                  # VayuTheme (Light & Dark design tokens)
│   │   └── widgets/                # VayuOrb, ChatView, HomeDashboardView, VoiceStudioView, SettingsView, etc.
│   ├── android/                    # Android manifest, permissions, deep links (vayu://auth-callback)
│   ├── test/                       # Unit & widget tests
│   ├── .env.example                # Environment variable template
│   └── pubspec.yaml                # Flutter dependencies
├── supabase/
│   ├── config.toml                 # Supabase project & Edge Function JWT config
│   ├── migrations/                 # SQL schemas (AI Image Studio & Cloud Memory Sync)
│   └── functions/                  # Edge Functions: chat-proxy, generate-image, edit-image, enhance-image, get-image-models, get-generation-status
├── web_app/                        # Lightweight web UI prototype
└── README.md
```

---

## Tech Stack

- **Framework**: Flutter & Dart (`>=3.3.0 <4.0.0`)
- **AI & Vision**: Google Gemini REST API (`http`)
- **Voice**: `speech_to_text`, `flutter_tts`
- **Android Native**: `torch_light`, `android_intent_plus`, `permission_handler`, `MethodChannel` (`com.vayu.assistant/device`)
- **Backend & Storage**: `supabase_flutter`, `shared_preferences`, Supabase Edge Functions (Deno/TypeScript)
- **Observability**: Custom OTLP/HTTP JSON client (`AmundTraceService`) for [Amund](https://amundai.com/)

---

## Getting Started

### 1. Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) (with Dart `>=3.3.0`)
- Android Studio / Android SDK (or a physical Android device with **USB Debugging** enabled)
- A Google AI Studio **Gemini API Key**
- A **Supabase** project (for authentication, cloud memory sync, and Image Studio Edge Functions)

### 2. Configure Environment Variables

Navigate to the Flutter app directory and create `.env` from `.env.example`:

```bash
cd vayu_flutter
cp .env.example .env
```

Fill in `vayu_flutter/.env` (never commit `.env` to Git):

```env
GEMINI_API_KEY=YOUR_GEMINI_API_KEY_HERE
SUPABASE_URL=https://your-project.supabase.co
SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_OR_PUBLISHABLE_KEY_HERE
AMUND_API_KEY=YOUR_AMUND_API_KEY_HERE
```

> **Optional**: Add `USE_CHAT_PROXY=true` if you want signed-in users to route Gemini requests through the `chat-proxy` Supabase Edge Function.

### 3. Supabase Setup (Auth, Sync & Edge Functions)

1. **Apply Database Migrations** from `supabase/migrations/`:
   - `20261204_ai_image_studio.sql`
   - `20261217_cloud_memory_sync.sql`
2. **Configure Auth Redirect URL**:
   In **Supabase Dashboard → Authentication → URL Configuration**, add the mobile deep-link redirect URL:
   ```text
   vayu://auth-callback
   ```
3. **Deploy Edge Functions** (optional, for Image Studio cloud providers & `chat-proxy`):
   - `chat-proxy`
   - `get-image-models`
   - `generate-image`
   - `edit-image`
   - `enhance-image`
   - `get-generation-status`

### 4. Run & Build

```bash
cd vayu_flutter

# Install Flutter packages
flutter pub get

# Run on a connected Android device
flutter run

# Build a release APK
flutter build apk --release

# Or build smaller ABI-split APKs
flutter build apk --split-per-abi
```

The release APK is generated at:
`vayu_flutter/build/app/outputs/flutter-apk/app-release.apk`

---

## Deploy on Vercel (Flutter Web + Serverless Proxy)

V.A.Y.U. includes pre-configured Vercel support (`vercel.json`, `scripts/vercel-build.sh`, and `api/chat.js`) so you can deploy the full Flutter Web app straight from GitHub without exposing `GEMINI_API_KEY` or `AMUND_API_KEY` in the browser bundle:

1. **Import Repository in Vercel**:
   Go to [Vercel](https://vercel.com/new) and import `DurgaAbhiram-07/VAYU-AI-Assistant` (leave **Root Directory** as `.`).
2. **Add Environment Variables** in **Vercel → Project Settings → Environment Variables**:
   - `GEMINI_API_KEY` *(Required — used server-side by `/api/chat`)*
   - `SUPABASE_URL` *(Optional — enables Auth, Cloud Sync & Image Studio)*
   - `SUPABASE_ANON_KEY` *(Optional — Supabase publishable/anon key)*
   - `AMUND_API_KEY` *(Optional — server-side Amund OTLP tracing from `/api/chat`)*
3. **Update Supabase Redirect URLs** (if using Auth on Web):
   In **Supabase Dashboard → Authentication → URL Configuration → Redirect URLs**, add:
   ```text
   https://your-project.vercel.app
   https://*.vercel.app/**
   ```
4. **Deploy**: Vercel automatically runs `bash scripts/vercel-build.sh` and publishes `vayu_flutter/build/web` with `/api/chat` handling Gemini & Amund requests securely.

---

## Testing & Verification

Run static analysis and the automated test suite from `vayu_flutter/`:

```bash
cd vayu_flutter
flutter analyze
flutter test
```

Included test suites in `vayu_flutter/test/`:
- `amund_trace_test.dart` — OTLP trace payload formatting, tool spans, and user feedback
- `image_studio_test.dart` — Model registry, routing, and Image Studio unit tests
- `phase_upgrades_test.dart` — Memory, productivity notes, and service upgrades
- `voice_wake_test.dart` — Wake-word phrase matching and inline command extraction
- `widget_test.dart` — Core app widget smoke tests

---

## Observability (Amund OTLP)

Because Amund does not currently ship a native Dart/Flutter SDK, V.A.Y.U. includes [`AmundTraceService`](vayu_flutter/lib/services/amund_trace_service.dart), a fail-silent **OpenTelemetry (OTLP/HTTP JSON)** client that exports traces directly to:

```text
https://api.amundai.com/api/v1/otlp/v1/traces
```

It records `gen_ai.*` and `amund.*` attributes covering Gemini latency, model selection, tool execution spans, run outcomes, and user thumbs-up/down feedback.

---

<p align="center">
  Built with Flutter, Gemini AI & Supabase • <strong>V.A.Y.U.</strong>
</p>
