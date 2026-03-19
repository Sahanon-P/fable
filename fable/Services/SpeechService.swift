//
//  SpeechService.swift
//  fable
//
//  Created by Sahanon Phisetpakasit on 8/3/2569 BE.
//

import Foundation
import Speech
import AVFoundation

// MARK: - Speech Service
// Handles microphone input and speech-to-text using Apple Speech framework

class SpeechService: ObservableObject {
    
    // MARK: - Published state
    @Published var isListening = false
    @Published var transcript  = ""
    @Published var error: String?
    
    // MARK: - Private
    private let speechRecognizer   = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var recognitionRequest : SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask    : SFSpeechRecognitionTask?
    private var audioEngine        = AVAudioEngine()
    
    // Called when user finishes speaking
    var onResult: ((String) -> Void)?
    
    // MARK: - Request permissions
    func requestPermissions() async -> Bool {
        // Microphone
        let micGranted = await AVAudioApplication.requestRecordPermission()
        guard micGranted else { return false }
        
        // Speech recognition
        return await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }
    
    // MARK: - Start listening
    func startListening() throws {
        print("[Speech] startListening called")
        let micPerm = AVAudioApplication.shared.recordPermission
        print("[Speech] mic permission=\(micPerm.rawValue) (0=undetermined,1=denied,2=granted)")

        stopListening()
        print("[Speech] stopListening done")
        audioEngine = AVAudioEngine()
        print("[Speech] fresh engine created")

        let audioSession = AVAudioSession.sharedInstance()
        let route = audioSession.currentRoute
        let inputs  = route.inputs.map  { "\($0.portType.rawValue)" }.joined(separator: ",")
        let outputs = route.outputs.map { "\($0.portType.rawValue)" }.joined(separator: ",")
        print("[Speech] category=\(audioSession.category.rawValue) otherPlaying=\(audioSession.isOtherAudioPlaying)")
        print("[Speech] route inputs=[\(inputs)] outputs=[\(outputs)]")
        print("[Speech] speechRecognizer available=\(speechRecognizer?.isAvailable ?? false)")

        try? audioSession.setActive(false)
        try audioSession.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetooth])
        print("[Speech] setCategory done")
        try audioSession.setActive(true)
        // Force built-in mic/speaker so Bluetooth A2DP (output-only) doesn't block recording
        try? audioSession.overrideOutputAudioPort(.speaker)
        print("[Speech] audio session activated, sampleRate=\(audioSession.sampleRate)")
        
        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        guard let recognitionRequest else { throw SpeechError.requestFailed }
        
        recognitionRequest.shouldReportPartialResults = true
        recognitionRequest.taskHint = .dictation
        
        let inputNode = audioEngine.inputNode
        
        recognitionTask = speechRecognizer?.recognitionTask(with: recognitionRequest) { [weak self] result, error in
            guard let self else { return }

            if let result {
                let text = result.bestTranscription.formattedString
                print("[Speech] transcript: \(text) isFinal=\(result.isFinal)")
                DispatchQueue.main.async { self.transcript = text }

                if result.isFinal {
                    DispatchQueue.main.async {
                        print("[Speech] final result, calling onResult (set=\(self.onResult != nil))")
                        self.stopListening()
                        self.onResult?(text)
                    }
                }
            }

            if let error {
                print("[Speech] recognition error: \(error)")
                DispatchQueue.main.async {
                    self.error = error.localizedDescription
                    self.stopListening()
                }
            }
        }
        
        let sampleRate = audioSession.sampleRate
        print("[Speech] installing tap sampleRate=\(sampleRate)")
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            self.recognitionRequest?.append(buffer)
        }

        audioEngine.prepare()
        try audioEngine.start()
        
        DispatchQueue.main.async {
            self.isListening = true
            self.transcript  = ""
        }
    }
    
    // MARK: - Stop listening
    func stopListening() {
        // Only touch inputNode if engine was running — accessing it while
        // the session is inactive initializes RemoteIO with 0 Hz, which
        // corrupts the session and causes '!pri' on the next setActive(true).
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionRequest = nil
        recognitionTask    = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)

        DispatchQueue.main.async {
            self.isListening = false
        }
    }
    
    // MARK: - Auto-stop after silence
    func startWithSilenceDetection(silenceTimeout: Double = 1.8) throws {
        var silenceTimer: Timer?
        var lastTranscript = ""

        print("[Speech] startWithSilenceDetection, onResult set=\(onResult != nil)")
        try startListening()

        silenceTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            guard let self else { return }

            if self.transcript != lastTranscript {
                lastTranscript = self.transcript
                silenceTimer?.invalidate()
                silenceTimer = Timer.scheduledTimer(withTimeInterval: silenceTimeout, repeats: false) { _ in
                    if !self.transcript.isEmpty {
                        let final = self.transcript
                        print("[Speech] silence detected, firing onResult with: \(final.prefix(60)) (set=\(self.onResult != nil))")
                        self.stopListening()
                        self.onResult?(final)
                    }
                }
            }
        }
    }
}

// MARK: - Errors
enum SpeechError: LocalizedError {
    case requestFailed
    case notAuthorized
    
    var errorDescription: String? {
        switch self {
        case .requestFailed:  return "Could not create speech recognition request"
        case .notAuthorized:  return "Microphone or speech recognition not authorized"
        }
    }
}
