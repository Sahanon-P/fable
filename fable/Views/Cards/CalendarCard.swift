//
//  CalendarCard.swift
//  fable
//
//  Created by Sahanon Phisetpakasit on 8/3/2569 BE.
//

import SwiftUI

// MARK: - Calendar Card

struct CalendarCard: View {
    let title: String?
    let events: [CalendarEvent]
    
    var body: some View {
        CardContainer(
            icon: "📅",
            iconBackground: Color(hex: "EDF4FF"),
            title: title ?? "Schedule",
            subtitle: formattedDate
        ) {
            VStack(spacing: 0) {
                ForEach(events) { event in
                    CalendarEventRow(event: event)
                    
                    if event.id != events.last?.id {
                        Divider()
                            .overlay(Color(hex: "F0E4D0"))
                    }
                }
            }
        }
    }
    
    private var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMMM d"
        return formatter.string(from: Date())
    }
}

// MARK: - Event Row
struct CalendarEventRow: View {
    let event: CalendarEvent
    
    var body: some View {
        HStack(spacing: 10) {
            // Time
            Text(event.time)
                .font(.custom("Nunito-Bold", size: 11))
                .foregroundColor(Color(hex: "8B6F52"))
                .frame(width: 54, alignment: .leading)
            
            // Color dot
            Circle()
                .fill(dotColor)
                .frame(width: 8, height: 8)
            
            // Title
            Text(event.title)
                .font(.custom("Nunito-SemiBold", size: 13))
                .foregroundColor(Color(hex: "1C1108"))
                .frame(maxWidth: .infinity, alignment: .leading)
            
            // Duration
            if let duration = event.duration {
                Text(duration)
                    .font(.custom("Nunito", size: 11))
                    .foregroundColor(Color(hex: "8B6F52"))
            }
        }
        .padding(.vertical, 8)
    }
    
    private var dotColor: Color {
        switch event.color {
        case "blue":   return Color(hex: "4A90E2")
        case "gold":   return Color(hex: "F5A623")
        case "teal":   return Color(hex: "2A9D8F")
        case "red":    return Color(hex: "E05252")
        case "purple": return Color(hex: "7C5CBF")
        case "green":  return Color(hex: "3A9E6E")
        default:       return Color(hex: "F5A623")
        }
    }
}
