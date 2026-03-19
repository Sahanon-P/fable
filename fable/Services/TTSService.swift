//
//  TTSService.swift
//  fable
//
//  Created by Sahanon Phisetpakasit on 8/3/2569 BE.
//

import Foundation
import AVFoundation

// MARK: - TTS Service
// Plays Fable's voice using ElevenLabs API

class TTSService: NSObject, ObservableObject, AVAudioPlayerDelegate {
    
    // MARK: - Config
    private let apiKey  = Config.elevenLabsKey
    private let voiceID = Config.voiceID
    private let model   = "eleven_turbo_v2"
    
    // MARK: - State
    @Published var isSpeaking = false
    var onFinished: (() -> Void)?
    
    // MARK: - Private
    private var audioPlayer: AVAudioPlayer?
    private var tempFileURL: URL?
    
    // MARK: - Speak
    func speak(_ text: String) async throws {
        guard let url = URL(string: "https://api.elevenlabs.io/v1/text-to-speech/\(voiceID)") else {
            throw TTSError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
        
        let body: [String: Any] = [
            "text": text,
            "model_id": model,
            "voice_settings": [
                "stability": 0.5,
                "similarity_boost": 0.8,
                "style": 0.3,
                "use_speaker_boost": true
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)

        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            let status = (response as? HTTPURLResponse)?.statusCode ?? -1
            print("[TTS] API failed, status=\(status), body=\(String(data: data, encoding: .utf8)?.prefix(200) ?? "?")")
            throw TTSError.apiFailed
        }

        print("[TTS] got audio data \(data.count) bytes, playing...")
        try await playAudio(data: data)
    }
    
    // MARK: - Play audio data
    @MainActor
    private func playAudio(data: Data) async throws {
        // Set audio session for playback
        let session = AVAudioSession.sharedInstance()
        print("[TTS] activating audio session (current category: \(session.category.rawValue))")
        try session.setCategory(.playAndRecord, mode: .default, options: [.duckOthers, .defaultToSpeaker, .allowBluetooth])
        try session.setActive(true)
        print("[TTS] audio session active")
        
        // Write to temp file (AVAudioPlayer needs a file or data)
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp3")
        
        try data.write(to: tempURL)
        tempFileURL = tempURL
        
        audioPlayer = try AVAudioPlayer(contentsOf: tempURL)
        audioPlayer?.delegate = self
        audioPlayer?.prepareToPlay()
        audioPlayer?.play()
        
        isSpeaking = true
    }
    
    // MARK: - Stop
    func stop() {
        audioPlayer?.stop()
        isSpeaking = false
        cleanupTemp()
    }
    
    // MARK: - AVAudioPlayerDelegate
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async {
            self.isSpeaking = false
            self.cleanupTemp()
            self.onFinished?()
        }
    }
    
    // MARK: - Cleanup temp file
    private func cleanupTemp() {
        if let url = tempFileURL {
            try? FileManager.default.removeItem(at: url)
            tempFileURL = nil
        }
    }
}

// MARK: - Errors
enum TTSError: LocalizedError {
    case invalidURL
    case apiFailed
    
    var errorDescription: String? {
        switch self {
        case .invalidURL:  return "Invalid ElevenLabs URL"
        case .apiFailed:   return "ElevenLabs API call failed"
        }
    }
}
