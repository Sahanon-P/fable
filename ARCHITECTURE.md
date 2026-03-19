# Fable iOS — Architecture

## Overview

Fable is an iOS voice-first AI assistant app. The user speaks to an AI agent (hosted on an OpenClaw gateway running on a Mac) and hears the response read back by ElevenLabs TTS. It also supports typed input and renders rich response cards (lists, calendars, maps, code blocks).

The architecture follows **MVVM** (Model–View–ViewModel) with three service layer objects sitting below the ViewModel.

---

## File Structure

```
fable/
├── fableApp.swift               # App entry point
├── ContentView.swift            # Root view, owns the ViewModel
├── Config.swift                 # Reads secrets from Info.plist
├── Secrets.xcconfig             # Secret values (not committed)
├── Info.plist                   # Injects xcconfig values into the bundle
│
├── Models/
│   └── FableResponse.swift      # All data model types
│
├── ViewModels/
│   └── FableViewModel.swift     # State machine + service wiring
│
├── Services/
│   ├── GatewayService.swift     # WebSocket connection to OpenClaw gateway
│   ├── SpeechService.swift      # Mic input + Apple Speech-to-Text
│   └── TTSService.swift         # ElevenLabs text-to-speech playback
│
└── Views/
    ├── ConversationView.swift   # Main chat UI
    ├── MessageRow.swift         # Single message bubble + card router
    ├── OrbView.swift            # Fullscreen orb (currently unused)
    └── Cards/
        ├── CalendarCard.swift
        ├── ListCard.swift
        ├── CodeCard.swift
        └── MapCard.swift
```

---

## Configuration & Secrets

### `Secrets.xcconfig`
Stores all secrets as key-value pairs. Never committed to git.
```
GATEWAY_URL   = wss://...
GATEWAY_TOKEN = ...
ELEVENLABS_API_KEY = ...
ELEVENLABS_VOICE_ID = ...
```

### `Info.plist`
References xcconfig variables using `$(VARIABLE_NAME)` syntax. This injects the secrets into the app's bundle at build time.

### `Config.swift`
A static enum that reads from `Bundle.main.infoDictionary`. Any missing key causes a `fatalError` at startup, making configuration errors obvious.
```swift
Config.gatewayURL    // wss://...
Config.gatewayToken  // bearer token
Config.elevenLabsKey // xi-api-key
Config.voiceID       // ElevenLabs voice ID
```

This pattern means secrets live in `Secrets.xcconfig` only. They never appear in source code.

---

## Entry Point

```
FableApp (@main)
  └── WindowGroup
        └── ContentView
              └── ConversationView(vm: FableViewModel)
```

`ContentView` creates the single `FableViewModel` as a `@StateObject` (owned, lives for the app's lifetime). It passes the vm down to `ConversationView` as `@ObservedObject`. On appear, it calls `vm.checkGateway()` (currently a no-op — gateway status is pushed reactively via Combine).

---

## State Machine — `FableViewModel`

`FableViewModel` is the central coordinator. It is `@MainActor` so all state mutations happen on the main thread without explicit `DispatchQueue.main` calls.

### States

```
enum AppState {
    case idle        // Default. Mic button available.
    case listening   // Mic is open, user is speaking.
    case thinking    // Message sent to gateway, awaiting response.
    case responding  // TTS is playing the response.
    case followUp    // (Legacy, currently transitions directly to idle)
}
```

### State transitions

```
idle ──[hold mic]──▶ listening
                         │
                  [release mic]
                         │
                         ▼
                     thinking ──[gateway replies]──▶ responding
                                                          │
                                                   [TTS finishes]
                                                          │
                                                          ▼
                                                        idle
```

If at any point an error occurs, the state resets to `idle` and `vm.error` is set, triggering an alert.

### Service wiring (done in `init`)

```swift
// 1. Mirror speech transcript into published property
speech.$transcript
    .receive(on: RunLoop.main)
    .assign(to: \.transcript, on: self)
    .store(in: &cancellables)

// 2. Mirror gateway connection state
gateway.$isConnected
    .receive(on: RunLoop.main)
    .assign(to: \.isGatewayOnline, on: self)
    .store(in: &cancellables)

// 3. When TTS finishes → return to idle
tts.onFinished = { [weak self] in
    Task { await self?.openFollowUpWindow() }  // sets appState = .idle
}

// 4. Connect to gateway on launch
Task { try? await gateway.connect() }
```

### `handleUserInput(_ text: String)`

The core async function that drives a full conversation turn:

```
1. Append user Message to messages[]
2. appState = .thinking
3. let raw = try await gateway.sendMessage(text)
4. Strip [[tts:...]] directives → display text
5. Extract [[tts:text]] content → voice text
6. Append fable Message to messages[]
7. appState = .responding
8. try await tts.speak(voiceText)
9. (tts.onFinished fires) → appState = .idle
```

### TTS Directive Stripping

The gateway wraps voice-only content and TTS parameters in custom directives:

```
[[tts:speed=1.05 stability=0.5 similarityBoost=0.8 style=0.3]]
[[tts:text]]This is what Fable says aloud.[[/tts:text]]
This is what appears in the chat bubble.
```

Two static methods handle this:

- **`displayText(from:)`** — removes all `[[tts:...]]` tags and `[[tts:text]]...[[/tts:text]]` blocks. What's left is shown in the chat bubble.
- **`voiceText(from:)`** — extracts only the content inside `[[tts:text]]...[[/tts:text]]`. Falls back to `displayText` if no such block exists.

---

## GatewayService

Manages a persistent WebSocket connection to the OpenClaw gateway using `URLSessionWebSocketTask`.

### Connection Handshake

```
iOS                              Gateway
 │                                  │
 │──── WebSocket connect ──────────▶│
 │                                  │
 │◀─── event: connect.challenge ────│  (contains a nonce)
 │                                  │
 │──── req: connect ───────────────▶│  (auth token, client info)
 │     { type: "req",               │
 │       method: "connect",         │
 │       params: {                  │
 │         client: { id:"cli",      │
 │                   mode:"cli" },  │
 │         role: "operator",        │
 │         auth: { token: "..." }   │
 │       }}                         │
 │                                  │
 │◀─── res: connect (ok: true) ─────│
 │                                  │
 │     [background receive loop     │
 │      starts here]                │
```

The nonce from the challenge is parsed but not currently used for signing (token-only auth is sufficient for local/Tailscale connections).

### Sending a Message

```swift
func sendMessage(_ text: String) async throws -> String
```

1. Connects if not already connected.
2. Registers `pendingChat` continuation **before** sending (avoids a race condition where a fast gateway response arrives before the continuation is registered).
3. Sends `req: chat.send` with `sessionKey` and message text.
4. The background receive loop routes the eventual response frame and calls `pendingChat?.resume(returning: text)`.

The `pendingChatReqID` is stored so that error `res` frames for this specific request can be routed to the same continuation.

### Background Receive Loop

Started once after the connect handshake. Runs forever in a `Task`:

```swift
while !Task.isCancelled {
    let msg = try await receive()   // blocks until next frame
    route(msg)
}
// on exit: resume any pending continuations with notConnected error
```

### Frame Router (`route`)

Handles three frame types:

| Frame | Condition | Action |
|-------|-----------|--------|
| `res` (ok: false) | id matches `pendingChatReqID` | resume pendingChat with error |
| `res` (ok: false) | other id | resume pendingReplies entry with error |
| `res` (ok: true) | any id | resume pendingReplies entry (void) |
| `event` / `chat` | state == "final" | extract text from `payload.message.content[0].text`, resume `pendingChat` |
| `event` / `agent` | streaming deltas | ignored (not streamed to UI) |
| top-level `role: "assistant"` | fallback | extract text, resume `pendingChat` |

The chat event payload structure from the gateway:
```json
{
  "type": "event",
  "event": "chat",
  "payload": {
    "sessionKey": "agent:main:fable-ios",
    "state": "final",
    "message": {
      "role": "assistant",
      "content": [{ "type": "text", "text": "..." }]
    }
  }
}
```

Delta events (partial streaming updates) arrive before the final but are ignored — the app waits for the single `state: "final"` event.

### Session Key

`"agent:main:fable-ios"` — identifies this iOS client's conversation session on the gateway. All `chat.send` requests include it so the gateway routes to the right agent session.

---

## SpeechService

Uses Apple's `Speech` framework and `AVAudioEngine` for on-device speech recognition.

### Key design decisions

- A **new `AVAudioEngine` instance** is created every `startListening()` call. Reusing a stopped engine causes its internal RemoteIO audio unit to retain a 0 Hz format from before the audio session was active, which makes `audioEngine.start()` throw `kAudioSessionInsufficientPriority (!pri)`.
- `stopListening()` only accesses `inputNode` (to remove the tap) if `audioEngine.isRunning`. Accessing `inputNode` on a stopped engine before the audio session is active also triggers the same 0 Hz initialization bug.
- Category is `.playAndRecord` with `.mixWithOthers` — more permissive than `.record`, avoids `!pri` when another audio session is active.
- `overrideOutputAudioPort(.speaker)` is called after activation to force the built-in mic when a Bluetooth A2DP device (speaker-only, no mic) is connected. A2DP has no input route, so without this override, no audio is captured.
- The tap format is built from `audioSession.sampleRate` (queried after activation) rather than `inputNode.outputFormat(forBus: 0)`, which can return 0 Hz before the engine connects to hardware.

### Flow

```
startListening()
  ├── stopListening()           // tear down any previous session safely
  ├── audioEngine = AVAudioEngine()   // fresh instance
  ├── setCategory(.playAndRecord, mixWithOthers)
  ├── setActive(true)
  ├── overrideOutputAudioPort(.speaker)
  ├── SFSpeechAudioBufferRecognitionRequest
  ├── speechRecognizer.recognitionTask(...)
  ├── inputNode.installTap(...)  // feeds mic audio into recognition
  └── audioEngine.start()

stopListening()
  ├── if audioEngine.isRunning:
  │     audioEngine.stop()
  │     inputNode.removeTap(onBus: 0)
  ├── recognitionRequest.endAudio()
  ├── recognitionTask.cancel()
  └── setActive(false, notifyOthersOnDeactivation)
```

### Published properties

- `transcript: String` — live partial transcription, updated on every partial result. Bound via Combine to `FableViewModel.transcript`.
- `isListening: Bool` — true while engine is running.

### `onResult` callback

Set but currently not used as the primary flow. The ViewModel grabs `speech.transcript` directly on `stopListening()` rather than waiting for a final recognition event. This enables true push-to-talk: release = send whatever was transcribed.

---

## TTSService

Calls ElevenLabs directly from the device (HTTP POST), downloads the MP3 audio bytes, writes to a temp file, and plays with `AVAudioPlayer`.

### Flow

```
speak(_ text: String)
  ├── POST https://api.elevenlabs.io/v1/text-to-speech/{voiceID}
  │     headers: xi-api-key
  │     body: { text, model_id: "eleven_turbo_v2", voice_settings: {...} }
  ├── receive audio/mpeg bytes
  ├── write to tmp/<UUID>.mp3
  ├── setCategory(.playAndRecord, defaultToSpeaker)
  ├── setActive(true)
  ├── AVAudioPlayer(contentsOf: tmpURL)
  └── player.play()

audioPlayerDidFinishPlaying(...)
  ├── isSpeaking = false
  ├── delete tmp file
  └── onFinished?()    // → FableViewModel sets appState = .idle
```

### Audio session sharing

Both SpeechService and TTSService use `.playAndRecord` category. This is intentional: switching between `.record` and `.playback` between mic and TTS sessions caused `!pri` errors. With the same category, the session stays active and compatible across both uses.

---

## Data Models

All defined in `FableResponse.swift`.

### `Message` (local UI state)

```swift
struct Message: Identifiable {
    let id: UUID
    let role: Role       // .user or .fable
    let text: String     // display text (directives stripped)
    let display: DisplayPayload?  // optional rich card
    let timestamp: Date
}
```

Stored in `vm.messages: [Message]`. Never persisted to disk — conversation resets on app relaunch or when the user taps the new conversation button.

### `FableResponse` (unused in current flow)

Originally intended to parse structured gateway responses:
```swift
struct FableResponse: Codable {
    let voice: String
    let showCard: Bool
    let display: DisplayPayload?
}
```
The gateway currently returns plain text (with TTS directives), so `FableResponse` is not decoded. `DisplayPayload` on `Message` is always `nil` in practice. The card rendering infrastructure is fully implemented but awaits a gateway update to send structured card data.

### `DisplayPayload` and card types

```swift
struct DisplayPayload: Codable {
    let type: DisplayType   // .list, .calendar, .map, .code, .text, .table, .action
    let title: String?
    let data: DisplayData?  // associated enum value
}

enum DisplayData: Codable {
    case text(String)
    case list([ListItem])
    case calendar([CalendarEvent])
    case map([MapLocation])
    case code(CodeBlock)
}
```

---

## Views

### `ConversationView`

The only active screen. Composed of three sections:

**Header** — Fable avatar, name, online indicator (green dot when `isGatewayOnline`), new conversation button.

**Message list** — `ScrollViewReader` wrapping a `LazyVStack` of `MessageRow`s. Auto-scrolls to bottom on:
- new message (`vm.messages.count` changes)
- transcript update (`vm.transcript` changes)
- state change (`vm.appState` changes, e.g. thinking bubble appears/disappears)

Two dynamic rows appear below the message list:
- **Live transcript bubble** — shown while `.listening` and transcript is non-empty. Orange bubble aligned right showing real-time speech-to-text.
- **Thinking/responding indicator** — three animated dots shown during `.thinking` and `.responding` states. Uses `@State var dotsAnimating` toggled by `.onAppear`/`.onDisappear` to drive a repeating `easeInOut` animation with staggered delays per dot.

**Bottom bar** — mic button (hold-to-talk) + text field + send button.

### Mic button gesture

Uses `onLongPressGesture(minimumDuration: 0.1, maximumDistance: 40, pressing:)` instead of `DragGesture(minimumDistance: 0)`.

- `minimumDuration: 0.1` — filters accidental touches during scrolling (touch must be held for 100ms)
- `maximumDistance: 40` — gesture cancels if the finger drifts more than 40pt, stopping recording if the user scrolls away
- `pressing:` closure — called with `true` on press-down (starts listening) and `false` on release or cancel (stops listening and sends)

### `MessageRow`

Renders one `Message`. Two sub-views:
- **Bubble** — orange for user (white text), white with border for Fable. Limited to 72% of screen width.
- **Display card** — routed by `DisplayPayload.type` to the appropriate card component. Animated in with `.move(edge: .bottom).combined(with: .opacity)`.

### Cards

All cards share `CardContainer` — a styled wrapper with an icon badge, title, optional subtitle, divider, and content area.

| Card | Data | Notes |
|------|------|-------|
| `CalendarCard` | `[CalendarEvent]` | Rows with time, color dot, title, duration |
| `ListCard` | `[ListItem]` | Numbered rows with optional subtitle |
| `CodeCard` | `CodeBlock` | Horizontal scroll, monospaced, copy button |
| `MapCard` | `[MapLocation]` | Static map preview + location rows with distance/rating |

### `OrbView` (unused)

A fullscreen animated orb with pulsing rings, waveform bars, and state labels. Originally shown during voice interaction. Replaced by inline chat indicators. The file remains in the project.

---

## Threading Model

| Location | Thread |
|----------|--------|
| `FableViewModel` | `@MainActor` — all state mutations on main thread |
| `GatewayService.route()` | Background (URLSession delegate queue) |
| `SpeechService` recognition callback | Background (Speech framework thread) → dispatches to main |
| `TTSService.audioPlayerDidFinishPlaying` | Background (AVAudioPlayer delegate) → dispatches to main |
| Combine `.receive(on: RunLoop.main)` | Ensures transcript/isConnected updates reach SwiftUI on main |

The primary concurrency primitive is `withCheckedThrowingContinuation` in `GatewayService.sendMessage`, which bridges the callback-based WebSocket receive loop into Swift's structured concurrency model used by the `@MainActor` ViewModel.

---

## Data Flow Diagram

```
[User holds mic button]
        │
        ▼
FableViewModel.startListening()
        │
        ▼
SpeechService.startListening()
  AVAudioEngine + SFSpeechRecognizer
        │  (live partial results)
        ▼
speech.$transcript ──Combine──▶ vm.transcript ──▶ live bubble in UI
        │
[User releases mic button]
        │
        ▼
FableViewModel.stopListening()
  grabs vm.transcript
        │
        ▼
FableViewModel.handleUserInput(text)
  append user Message → messages[]
  appState = .thinking → thinking dots shown
        │
        ▼
GatewayService.sendMessage(text)
  WebSocket req: chat.send
  await pendingChat continuation...
        │
        │  (gateway processes via Claude)
        │
  event: chat, state=final arrives
  route() resumes continuation with text
        │
        ▼
  raw response text
        │
        ├──▶ displayText(from:) ──▶ append fable Message → messages[]
        └──▶ voiceText(from:)
                  │
                  ▼
        appState = .responding
                  │
                  ▼
        TTSService.speak(voiceText)
          POST ElevenLabs API
          play MP3 via AVAudioPlayer
                  │
          [audio finishes]
                  │
                  ▼
        tts.onFinished → appState = .idle
```
