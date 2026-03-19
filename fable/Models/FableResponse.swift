//
//  FableResponse.swift
//  fable
//
//  Created by Sahanon Phisetpakasit on 8/3/2569 BE.
//

import Foundation

// MARK: - Main response from Fable gateway
struct FableResponse: Codable {
    let voice: String
    let showCard: Bool
    let display: DisplayPayload?

    enum CodingKeys: String, CodingKey {
        case voice
        case showCard = "show_card"
        case display
    }
}

// MARK: - Display card payload
struct DisplayPayload: Codable {
    let type: DisplayType
    let title: String?
    let data: DisplayData?
}

// MARK: - Card types
enum DisplayType: String, Codable {
    case text
    case list
    case table
    case calendar
    case map
    case code
    case action
}

// MARK: - Flexible data container
enum DisplayData: Codable {
    case text(String)
    case list([ListItem])
    case calendar([CalendarEvent])
    case map([MapLocation])
    case code(CodeBlock)

    // Custom decode based on parent type — handled in DisplayPayload
}

// MARK: - List item
struct ListItem: Codable, Identifiable {
    let id: UUID
    let text: String
    let subtitle: String?

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = UUID()
        self.text = try container.decode(String.self, forKey: .text)
        self.subtitle = try container.decodeIfPresent(String.self, forKey: .subtitle)
    }

    enum CodingKeys: String, CodingKey {
        case text, subtitle
    }
}

// MARK: - Calendar event
struct CalendarEvent: Codable, Identifiable {
    let id: UUID
    let title: String
    let time: String
    let duration: String?
    let color: String?

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = UUID()
        self.title = try container.decode(String.self, forKey: .title)
        self.time = try container.decode(String.self, forKey: .time)
        self.duration = try container.decodeIfPresent(String.self, forKey: .duration)
        self.color = try container.decodeIfPresent(String.self, forKey: .color)
    }

    enum CodingKeys: String, CodingKey {
        case title, time, duration, color
    }
}

// MARK: - Map location
struct MapLocation: Codable, Identifiable {
    let id: UUID
    let name: String
    let address: String?
    let distance: String?
    let rating: Double?
    let walkTime: String?

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = UUID()
        self.name = try container.decode(String.self, forKey: .name)
        self.address = try container.decodeIfPresent(String.self, forKey: .address)
        self.distance = try container.decodeIfPresent(String.self, forKey: .distance)
        self.rating = try container.decodeIfPresent(Double.self, forKey: .rating)
        self.walkTime = try container.decodeIfPresent(String.self, forKey: .walkTime)
    }

    enum CodingKeys: String, CodingKey {
        case name, address, distance, rating
        case walkTime = "walk_time"
    }
}

// MARK: - Code block
struct CodeBlock: Codable {
    let language: String
    let code: String
}

// MARK: - Conversation message (local UI state)
struct Message: Identifiable {
    let id = UUID()
    let role: Role
    let text: String
    let display: DisplayPayload?
    let timestamp: Date

    enum Role {
        case user, fable
    }

    init(role: Role, text: String, display: DisplayPayload? = nil) {
        self.role = role
        self.text = text
        self.display = display
        self.timestamp = Date()
    }
}
