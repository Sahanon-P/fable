//
//  FableViewModel.swift
//  fable
//
//  Created by Sahanon Phisetpakasit on 8/3/2569 BE.
//

import Foundation
import Combine

// MARK: - Fable View Model
// Wires together Gateway, Speech and TTS services
// Manages conversation state machine

@MainActor
class FableViewModel: ObservableObject {
    
    // MARK: - Services
    private let gateway = GatewayService()
    private let speech  = SpeechService()
    private let tts     = TTSService()
    
    // MARK: - Conversation state machine
    enum AppState {
        case idle           // waiting for wake word / tap
        case listening      // mic open, hearing user
        case thinking       // sent to gateway, waiting for response
        case responding     // Fable is speaking
        case followUp       // follow-up window open (8 seconds)
    }
    
    // MARK: - Published state
    @Published var appState: AppState   = .idle
    @Published var messages: [Message] = []
    @Published var transcript           = ""
    @Published var error: String?
    @Published var isGatewayOnline      = false
    @Published var followUpSecondsLeft  = 8
    
    // MARK: - Private
    private var followUpTimer: Timer?
    private var cancellables  = Set<AnyCancellable>()
    
    // MARK: - Init
    init() {
        // Mirror speech transcript into our published property
            speech.$transcript
                .receive(on: RunLoop.main)
                .assign(to: \.transcript, on: self)
                .store(in: &cancellables)
            
            // When TTS finishes → open follow-up window
            tts.onFinished = { [weak self] in
                print("[VM] TTS finished, opening follow-up window")
                Task { await self?.openFollowUpWindow() }
            }
            
            // Mirror gateway connection state into our published property
            gateway.$isConnected
                .receive(on: RunLoop.main)
                .assign(to: \.isGatewayOnline, on: self)
                .store(in: &cancellables)

            // Connect to gateway on launch
            Task { try? await gateway.connect() }
    }

    // MARK: - Check gateway health (isGatewayOnline is now kept in sync automatically)
    func checkGateway() async { }
    
    // MARK: - Request permissions
    func requestPermissions() async {
        let granted = await speech.requestPermissions()
        if !granted {
            error = "Microphone or speech recognition permission denied"
        }
    }
    
    // MARK: - Start listening (tap mic)
    func startListening() {
        guard appState == .idle || appState == .followUp else { return }
        cancelFollowUpTimer()

        do {
            appState = .listening
            transcript = ""
            try speech.startListening()
        } catch {
            self.error = error.localizedDescription
            appState = .idle
        }
    }

    // MARK: - Stop listening manually → send whatever was transcribed
    func stopListening() {
        let finalText = transcript
        speech.stopListening()
        transcript = ""
        guard !finalText.trimmingCharacters(in: .whitespaces).isEmpty else {
            appState = .idle
            return
        }
        Task { await handleUserInput(finalText) }
    }
    
    // MARK: - Handle user input → send to gateway
    func handleUserInput(_ text: String) async {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else {
            appState = .idle
            return
        }

        messages.append(Message(role: .user, text: text))
        appState = .thinking
        transcript = ""

        do {
            print("[VM] sending to gateway: \(text.prefix(60))")
            let raw = try await gateway.sendMessage(text)
            print("[VM] got raw response (\(raw.count) chars): \(raw.prefix(120))")
            let display = Self.displayText(from: raw)
            let voice   = Self.voiceText(from: raw)
            print("[VM] display: \(display.prefix(80))")
            print("[VM] voice: \(voice.prefix(80))")
            messages.append(Message(role: .fable, text: display))
            print("[VM] appended fable message, count=\(messages.count)")
            appState = .responding
            print("[VM] calling tts.speak")
            try await tts.speak(voice)
            print("[VM] tts.speak done")
        } catch {
            print("[VM] error: \(error)")
            self.error = error.localizedDescription
            appState = .idle
        }
    }

    // MARK: - TTS directive stripping

    /// Text shown in the UI: all [[tts:...]] tags and [[tts:text]] blocks removed.
    private static func displayText(from raw: String) -> String {
        var s = raw
        // Remove [[tts:text]]...[[/tts:text]] blocks (voice-only transcript)
        s = s.replacingOccurrences(
            of: #"\[\[tts:text\]\].*?\[\[/tts:text\]\]"#,
            with: "", options: [.regularExpression, .caseInsensitive]
        )
        // Remove remaining [[tts:...]] parameter directives
        s = s.replacingOccurrences(
            of: #"\[\[/?tts:[^\]]*\]\]"#,
            with: "", options: [.regularExpression, .caseInsensitive]
        )
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Text sent to TTS: content of [[tts:text]] blocks, or displayText if absent.
    private static func voiceText(from raw: String) -> String {
        guard let regex = try? NSRegularExpression(
            pattern: #"\[\[tts:text\]\]([\s\S]*?)\[\[/tts:text\]\]"#,
            options: .caseInsensitive
        ) else { return displayText(from: raw) }
        let ns = raw as NSString
        var parts: [String] = []
        for match in regex.matches(in: raw, range: NSRange(location: 0, length: ns.length)) {
            if match.numberOfRanges > 1 {
                parts.append(ns.substring(with: match.range(at: 1)))
            }
        }
        let voice = parts.joined().trimmingCharacters(in: .whitespacesAndNewlines)
        return voice.isEmpty ? displayText(from: raw) : voice
    }
    
    // MARK: - Send typed message
    func sendTyped(_ text: String) {
        Task { await handleUserInput(text) }
    }
    
    // MARK: - After TTS finishes → return to idle
    private func openFollowUpWindow() {
        appState = .idle
    }
    
    private func cancelFollowUpTimer() {
        followUpTimer?.invalidate()
        followUpTimer = nil
    }
    
    // MARK: - Dismiss error
    func dismissError() {
        error = nil
    }
    
    // MARK: - Clear conversation
    func clearConversation() {
        messages = []
    }
}
