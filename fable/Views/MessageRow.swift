//
//  MessageRow.swift
//  fable
//
//  Created by Sahanon Phisetpakasit on 8/3/2569 BE.
//

import SwiftUI

// MARK: - Message Row
// Renders a single message — bubble + optional display card

struct MessageRow: View {
    let message: Message
    
    var body: some View {
        VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 6) {
            // Chat bubble
            HStack(alignment: .bottom, spacing: 8) {
                if message.role == .fable {
                    fableAvatar
                }
                
                bubble
                
                if message.role == .user {
                    Spacer(minLength: 40)
                }
            }
            
            // Display card (if present)
            if let display = message.display, display.data != nil {
                displayCard(display)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }
    
    // MARK: - Avatar
    private var fableAvatar: some View {
        Text("🐺")
            .frame(width: 28, height: 28)
            .background(
                LinearGradient(
                    colors: [Color(hex: "F5A623"), Color(hex: "F08030")],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(Circle())
    }
    
    // MARK: - Bubble
    private var bubble: some View {
        Text(message.text)
            .font(.custom("Nunito-SemiBold", size: 14))
            .foregroundColor(message.role == .user ? .white : Color(hex: "3D2B1A"))
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                message.role == .user
                ? AnyView(Color(hex: "F5A623"))
                : AnyView(Color.white
                    .overlay(
                        RoundedRectangle(cornerRadius: 18)
                            .stroke(Color(hex: "F0E4D0"), lineWidth: 1.5)
                    ))
            )
            .clipShape(
                RoundedRectangle(cornerRadius: 18)
            )
            .frame(maxWidth: UIScreen.main.bounds.width * 0.72, alignment: message.role == .user ? .trailing : .leading)
    }
    
    // MARK: - Display card router
    @ViewBuilder
    private func displayCard(_ display: DisplayPayload) -> some View {
        switch display.type {
        case .calendar:
            if case .calendar(let events) = display.data {
                CalendarCard(title: display.title, events: events)
            }
        case .list:
            if case .list(let items) = display.data {
                ListCard(title: display.title, items: items)
            }
        case .code:
            if case .code(let block) = display.data {
                CodeCard(title: display.title, block: block)
            }
        case .map:
            if case .map(let locations) = display.data {
                MapCard(title: display.title, locations: locations)
            }
        case .text:
            if case .text(let content) = display.data {
                TextCard(title: display.title, content: content)
            }
        default:
            EmptyView()
        }
    }
}

// MARK: - Shared card container
struct CardContainer<Content: View>: View {
    let icon: String
    let iconBackground: Color
    let title: String
    let subtitle: String?
    @ViewBuilder let content: () -> Content
    
    var body: some View {
        VStack(spacing: 0) {
            // Card header
            HStack(spacing: 8) {
                Text(icon)
                    .frame(width: 28, height: 28)
                    .background(iconBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.custom("Nunito-ExtraBold", size: 13))
                        .foregroundColor(Color(hex: "1C1108"))
                    if let subtitle {
                        Text(subtitle)
                            .font(.custom("Nunito", size: 11))
                            .foregroundColor(Color(hex: "8B6F52"))
                    }
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color(hex: "FFFAF4"))
            
            Divider()
                .overlay(Color(hex: "F0E4D0"))
            
            content()
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
        }
        .background(Color(hex: "FFFAF4"))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color(hex: "F0E4D0"), lineWidth: 1.5)
        )
        .shadow(color: .black.opacity(0.06), radius: 12)
    }
}

// MARK: - Text card
struct TextCard: View {
    let title: String?
    let content: String
    
    var body: some View {
        CardContainer(
            icon: "📝",
            iconBackground: Color(hex: "FFE4CC"),
            title: title ?? "Note",
            subtitle: nil
        ) {
            Text(content)
                .font(.custom("Nunito", size: 13))
                .foregroundColor(Color(hex: "3D2B1A"))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
