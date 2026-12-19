# V.A.Y.U. — Virtual Assistant for Your Universe (Flutter)

A minimal, high-performance Flutter AI personal assistant featuring a 60fps CustomPainter **Minimal Arc Reactor**, **Gemini AI** (English / Telugu / Tenglish), **Native Voice (TTS + STT)**, **Optical Scan (Vision)**, and **Android System Commands** via Gemini Function Calling.

## Features
- **Obsidian Dark & Crisp Light Themes** with hairline borders and thumb-zone ergonomics.
- **60fps Minimal Arc Reactor** (`CustomPainter`): `ready`, `listening`, `thinking`, and `speaking` states.
- **Gemini AI + Function Calling**:
  - Toggle Flashlight (`toggle_flashlight`)
  - Open Installed Apps (`open_app` — YouTube, WhatsApp, Instagram, Spotify, Chrome, Maps, Settings, Calculator, Camera)
  - Set Native Android Alarms (`set_alarm`)
  - Start Built-in Countdown Timer (`start_timer`)
- **Native Voice**: `flutter_tts` (auto Telugu `te-IN` / English `en-IN` detection) + `speech_to_text` + Haptic Feedback.
- **Optical Scan**: Snap a live photo or pick from gallery for Gemini Vision analysis.

## Quick Setup (Antigravity / VS Code / Terminal)

1. **Generate platform scaffolding** (if needed for gradle/xcode wrappers):
   ```bash
   flutter create . --project-name vayu_flutter
   ```
   *(Keep the included `lib/`, `pubspec.yaml`, `.env`, and `AndroidManifest.xml` permissions.)*

2. **Install dependencies:**
   ```bash
   flutter pub get
   ```

3. **Add your Gemini API Key:**
   Open `.env` and replace `YOUR_GEMINI_API_KEY_HERE` with your actual key from Google AI Studio.

4. **Run on your Android phone (USB Debugging ON):**
   ```bash
   flutter run
   ```

5. **Build Installable APK:**
   ```bash
   flutter build apk --release
   ```
   *(For smaller ~18MB APKs: `flutter build apk --split-per-abi`)*
