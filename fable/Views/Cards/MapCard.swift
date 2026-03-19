//
//  MapCard.swift
//  fable
//
//  Created by Sahanon Phisetpakasit on 8/3/2569 BE.
//

import SwiftUI
import MapKit

// MARK: - Map Card

struct MapCard: View {
    let title: String?
    let locations: [MapLocation]
    
    var body: some View {
        CardContainer(
            icon: "🗺️",
            iconBackground: Color(hex: "E8F4FF"),
            title: title ?? "Nearby",
            subtitle: "\(locations.count) places"
        ) {
            VStack(spacing: 12) {
                // Map preview
                Map(coordinateRegion: .constant(MKCoordinateRegion(
                    center: CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194),
                    span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
                )))
                .frame(height: 120)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .disabled(true)
                
                // Location list
                VStack(spacing: 0) {
                    ForEach(Array(locations.enumerated()), id: \.element.id) { index, location in
                        MapLocationRow(location: location, index: index)
                        
                        if index < locations.count - 1 {
                            Divider()
                                .overlay(Color(hex: "F0E4D0"))
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Map Location Row
struct MapLocationRow: View {
    let location: MapLocation
    let index: Int
    
    private let icons = ["☕", "🫖", "🌿", "🍜", "🏪"]
    private let iconBGs = ["FFE4CC", "E8F4FF", "D8F5E9", "FFF0DC", "F0E8FF"]
    
    var body: some View {
        HStack(spacing: 10) {
            // Icon
            Text(icons[index % icons.count])
                .frame(width: 32, height: 32)
                .background(Color(hex: iconBGs[index % iconBGs.count]))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            
            // Name + address
            VStack(alignment: .leading, spacing: 2) {
                Text(location.name)
                    .font(.custom("Nunito-Bold", size: 13))
                    .foregroundColor(Color(hex: "1C1108"))
                
                HStack(spacing: 4) {
                    if let distance = location.distance {
                        Text(distance)
                            .font(.custom("Nunito", size: 11))
                            .foregroundColor(Color(hex: "8B6F52"))
                    }
                    if let rating = location.rating {
                        Text("⭐ \(String(format: "%.1f", rating))")
                            .font(.custom("Nunito", size: 11))
                            .foregroundColor(Color(hex: "8B6F52"))
                    }
                }
            }
            
            Spacer()
            
            // Walk time
            if let walkTime = location.walkTime {
                Text(walkTime)
                    .font(.custom("Nunito-Bold", size: 11))
                    .foregroundColor(Color(hex: "2A9D8F"))
            }
        }
        .padding(.vertical, 8)
    }
}
