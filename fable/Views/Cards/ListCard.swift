//
//  ListCard.swift
//  fable
//
//  Created by Sahanon Phisetpakasit on 8/3/2569 BE.
//

import SwiftUI

// MARK: - List Card

struct ListCard: View {
    let title: String?
    let items: [ListItem]
    
    var body: some View {
        CardContainer(
            icon: "📋",
            iconBackground: Color(hex: "F0FFF4"),
            title: title ?? "List",
            subtitle: "\(items.count) items"
        ) {
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    ListItemRow(item: item, number: index + 1)
                    
                    if index < items.count - 1 {
                        Divider()
                            .overlay(Color(hex: "F0E4D0"))
                    }
                }
            }
        }
    }
}

// MARK: - List Item Row
struct ListItemRow: View {
    let item: ListItem
    let number: Int
    
    var body: some View {
        HStack(spacing: 10) {
            // Number badge
            Text("\(number)")
                .font(.custom("Nunito-ExtraBold", size: 11))
                .foregroundColor(Color(hex: "F5A623"))
                .frame(width: 22, height: 22)
                .background(Color(hex: "FFE4CC"))
                .clipShape(Circle())
            
            VStack(alignment: .leading, spacing: 2) {
                Text(item.text)
                    .font(.custom("Nunito-SemiBold", size: 13))
                    .foregroundColor(Color(hex: "1C1108"))
                
                if let subtitle = item.subtitle {
                    Text(subtitle)
                        .font(.custom("Nunito", size: 11))
                        .foregroundColor(Color(hex: "8B6F52"))
                }
            }
            
            Spacer()
        }
        .padding(.vertical, 8)
    }
}
