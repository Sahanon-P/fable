//
//  GatewayService.swift
//  fable
//
//  Created by Sahanon Phisetpakasit on 8/3/2569 BE.
//
import Foundation

// MARK: - Gateway Service
// Communicates with OpenClaw gateway over WebSocket

class GatewayService: NSObject, ObservableObject, URLSessionWebSocketDelegate {

    // MARK: - Config
    private let gatewayURL = Config.gatewayURL
    private let authToken  = Config.gatewayToken

    // MARK: - State
    @Published var isConnected = false

    // MARK: - Session
    private let sessionKey = "agent:main:fable-ios"

    // MARK: - Private
    private var webSocket: URLSessionWebSocketTask?
    private var session: URLSession!
    private var receiveTask: Task<Void, Never>?

    // Pending acks for non-chat req/res pairs (keyed by req id)
    private var pendingReplies: [String: CheckedContinuation<Void, Error>] = [:]
    // Fulfilled with complete text when the final chat event arrives
    private var pendingChat: CheckedContinuation<String, Error>?
    // The req id of the in-flight chat.send, used to route res errors to pendingChat
    private var pendingChatReqID: String?

    override init() {
        super.init()
        session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
    }

    // MARK: - Connect
    func connect() async throws {
        guard !isConnected else { return }

        webSocket?.cancel(with: .normalClosure, reason: nil)
        webSocket = nil

        let wsURL = gatewayURL
            .replacingOccurrences(of: "https://", with: "wss://")
            .replacingOccurrences(of: "http://", with: "ws://")

        guard let url = URL(string: wsURL) else { throw GatewayError.invalidURL }

        webSocket = session.webSocketTask(with: url)
        webSocket?.resume()

        // Wait for connect.challenge
        var nonce: String?
        for _ in 0..<10 {
            let msg = try await receive()
            if let n = parseNonce(from: msg) { nonce = n; break }
        }
        guard let nonce else {
            throw GatewayError.handshakeFailed
        }

        // TODO: Add device identity (Ed25519 signing) for remote connections.
        // For now, token-only auth — sufficient for loopback/local gateway.

        let reqID = UUID().uuidString
        let connectParams: [String: Any] = [
            "minProtocol": 3,
            "maxProtocol": 3,
            "client": [
                "id":       "cli",
                "version":  "1.0.0",
                "platform": "ios",
                "mode":     "cli"
            ],
            "role":   "operator",
            "scopes": ["operator.read", "operator.write"],
            "auth":   ["token": authToken]
        ]
        let connectPayload: [String: Any] = [
            "type":   "req",
            "id":     reqID,
            "method": "connect",
            "params": connectParams
        ]

        if let json = try? JSONSerialization.data(withJSONObject: connectPayload),
           let jsonStr = String(data: json, encoding: .utf8) {
        }
        try await send(connectPayload)

        // Wait for connect response
        for _ in 0..<10 {
            let msg = try await receive()
            guard let data = msg.data(using: .utf8),
                  let frame = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  frame["type"] as? String == "res",
                  frame["id"]   as? String == reqID else { continue }
            let ok = (frame["ok"] as? Bool) ?? ((frame["ok"] as? Int) == 1)
            guard ok else {
                throw GatewayError.unauthorized
            }
            DispatchQueue.main.async { self.isConnected = true }
            self.startReceiveLoop()
            return
        }
        throw GatewayError.handshakeFailed
    }

    // MARK: - Send message to Fable agent
    func sendMessage(_ text: String) async throws -> String {
        print("[GW] sendMessage: isConnected=\(isConnected) receiveTaskDone=\(receiveTask?.isCancelled ?? true)")
        if !isConnected { try await connect() }

        let msgID = UUID().uuidString
        let payload: [String: Any] = [
            "type":   "req",
            "id":     msgID,
            "method": "chat.send",
            "params": ["sessionKey": sessionKey, "message": text, "idempotencyKey": UUID().uuidString]
        ]

        print("[GW] registering pendingChat, reqID=\(msgID.prefix(8))")
        return try await withCheckedThrowingContinuation { cont in
            pendingChatReqID = msgID
            pendingChat      = cont
            Task { [weak self] in
                guard let self else { return }
                do {
                    try await self.send(payload)
                    print("[GW] chat.send sent OK, waiting for reply...")
                } catch {
                    print("[GW] send threw: \(error)")
                    self.pendingChatReqID = nil
                    self.pendingChat?.resume(throwing: error)
                    self.pendingChat = nil
                }
            }
        }
    }

    // MARK: - Ping
    func ping() async -> Bool {
        guard !isConnected else { return true }
        do { try await connect(); return true } catch { return false }
    }

    // MARK: - Background receive loop (started after connect)
    private func startReceiveLoop() {
        receiveTask?.cancel()
        receiveTask = Task { [weak self] in
            guard let self else { return }
            print("[GW] receive loop started")
            while !Task.isCancelled {
                do {
                    let msg = try await self.receive()
                    print("[GW] rx: \(msg.prefix(200))")
                    self.route(msg)
                } catch {
                    print("[GW] receive loop error: \(error)")
                    break
                }
            }
            print("[GW] receive loop exited")
            for (_, cont) in self.pendingReplies { cont.resume(throwing: GatewayError.notConnected) }
            self.pendingReplies.removeAll()
            self.pendingChatReqID = nil
            self.pendingChat?.resume(throwing: GatewayError.notConnected)
            self.pendingChat = nil
            DispatchQueue.main.async { self.isConnected = false }
        }
    }

    // MARK: - Frame router
    private func route(_ json: String) {
        guard let data  = json.data(using: .utf8),
              let frame = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            print("[GW] route: failed to parse JSON")
            return
        }

        let frameType  = frame["type"]  as? String ?? "nil"
        let frameEvent = frame["event"] as? String ?? "nil"
        let frameRole  = frame["role"]  as? String ?? "nil"
        print("[GW] route: type=\(frameType) event=\(frameEvent) role=\(frameRole) pendingChat=\(pendingChat != nil)")

        switch frame["type"] as? String {

        case "res":
            let id = frame["id"] as? String ?? ""
            let ok = (frame["ok"] as? Bool) ?? ((frame["ok"] as? Int) == 1)
            print("[GW] res id=\(id.prefix(8)) ok=\(ok) matchesChatReq=\(id == pendingChatReqID)")
            if !ok {
                let msg = (frame["error"] as? [String: Any])?["message"] as? String ?? "request failed"
                print("[GW] res error: \(msg)")
                if id == pendingChatReqID {
                    pendingChatReqID = nil
                    pendingChat?.resume(throwing: GatewayError.serverError(0))
                    pendingChat = nil
                } else {
                    pendingReplies.removeValue(forKey: id)?.resume(throwing: GatewayError.serverError(0))
                }
            } else {
                pendingReplies.removeValue(forKey: id)?.resume()
            }

        case "event" where frame["event"] as? String == "chat":
            guard let payload = frame["payload"] as? [String: Any] else {
                print("[GW] chat event: missing payload")
                return
            }
            let state = payload["state"] as? String ?? "nil"
            print("[GW] chat event state=\(state)")

            // Only handle the final message, not deltas
            guard state == "final" else { return }

            // payload = { sessionKey, state, message: { role, content: [...] } }
            if let message = payload["message"] as? [String: Any],
               message["role"] as? String == "assistant",
               let content = message["content"] as? [[String: Any]],
               let first   = content.first(where: { $0["type"] as? String == "text" }),
               let text    = first["text"] as? String {
                print("[GW] chat final text: \(text.prefix(80))")
                pendingChat?.resume(returning: text)
                pendingChat = nil
                return
            }
            print("[GW] chat final: could not extract text from message")

        case _ where frame["role"] as? String == "assistant":
            guard let content = frame["content"] as? [[String: Any]],
                  let first   = content.first(where: { $0["type"] as? String == "text" }),
                  let text    = first["text"] as? String else { return }
            print("[GW] top-level assistant: \(text.prefix(80))")
            pendingChat?.resume(returning: text)
            pendingChat = nil

        default:
            break
        }
    }

    // MARK: - Send
    private func send(_ dict: [String: Any]) async throws {
        guard let webSocket else { throw GatewayError.notConnected }
        let data   = try JSONSerialization.data(withJSONObject: dict)
        let string = String(data: data, encoding: .utf8) ?? ""
        try await webSocket.send(.string(string))
    }

    // MARK: - Receive
    private func receive() async throws -> String {
        guard let webSocket else { throw GatewayError.notConnected }
        switch try await webSocket.receive() {
        case .string(let text): return text
        case .data(let data):   return String(data: data, encoding: .utf8) ?? ""
        @unknown default:       return ""
        }
    }

    // MARK: - Parse nonce from connect.challenge event
    private func parseNonce(from json: String) -> String? {
        guard let data    = json.data(using: .utf8),
              let dict    = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              dict["type"]  as? String == "event",
              dict["event"] as? String == "connect.challenge",
              let payload = dict["payload"] as? [String: Any] else { return nil }
        if let s = payload["nonce"] as? String  { return s }
        if let n = payload["nonce"] as? NSNumber { return n.stringValue }
        return nil
    }

    // MARK: - Disconnect
    func disconnect() {
        receiveTask?.cancel()
        receiveTask = nil
        webSocket?.cancel(with: .normalClosure, reason: nil)
        webSocket = nil
        DispatchQueue.main.async { self.isConnected = false }
    }

    // MARK: - URLSessionWebSocketDelegate
    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask,
                    didCloseWith closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        DispatchQueue.main.async { self.isConnected = false }
        if let reason, let text = String(data: reason, encoding: .utf8) {
        }
    }
}

// MARK: - Errors
enum GatewayError: LocalizedError {
    case invalidURL
    case notConnected
    case handshakeFailed
    case serverError(Int)
    case invalidResponse
    case unauthorized
    case gatewayOffline

    var errorDescription: String? {
        switch self {
        case .invalidURL:         return "Invalid gateway URL"
        case .notConnected:       return "Not connected to gateway"
        case .handshakeFailed:    return "WebSocket handshake failed"
        case .serverError(let c): return "Server error: \(c)"
        case .invalidResponse:    return "Invalid response"
        case .unauthorized:       return "Invalid auth token"
        case .gatewayOffline:     return "Fable's brain is offline — is your Mac awake?"
        }
    }
}
