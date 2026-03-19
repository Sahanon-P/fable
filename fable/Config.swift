//
//  Config.swift
//  fable
//
//  Created by Sahanon Phisetpakasit on 8/3/2569 BE.
//

import Foundation

// MARK: - App Configuration
// Reads values from Info.plist which are injected from Secrets.xcconfig

enum Config {
    static func value(for key: String) -> String {
        guard let value = Bundle.main.infoDictionary?[key] as? String else {
            fatalError("Missing config key: \(key) — check Secrets.xcconfig")
        }
        return value
    }
    
    static var gatewayURL: String    { value(for: "GATEWAY_URL") }
    static var gatewayToken: String  { value(for: "GATEWAY_TOKEN") }
    static var elevenLabsKey: String { value(for: "ELEVENLABS_API_KEY") }
    static var voiceID: String       { value(for: "ELEVENLABS_VOICE_ID") }
}
