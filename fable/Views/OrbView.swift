//
//  OrbView.swift
//  fable
//
//  Created by Sahanon Phisetpakasit on 8/3/2569 BE.
//

import SwiftUI

// MARK: - Orb View
// Full screen listening / responding state

struct OrbView: View {
    @ObservedObject var vm: FableViewModel
    @State private var pulse = false
    @State private var ringScale1: CGFloat = 1.0
    @State private var ringScale2: CGFloat = 1.0
    @State private var ringScale3: CGFloat = 1.0
    @State private var ringOpacity1: Double = 0.15
    @State private var ringOpacity2: Double = 0.10
    @State private var ringOpacity3: Double = 0.05
    
    var body: some View {
        ZStack {
            // Background
            Color(hex: "FFF8EE").ignoresSafeArea()
            
            VStack(spacing: 32) {
                Spacer()
                
                // State label
                stateLabel
                
                // Orb
                ZStack {
                    // Pulse rings
                    Circle()
                        .fill(Color(hex: "F5A623").opacity(ringOpacity1))
                        .frame(width: 200, height: 200)
                        .scaleEffect(ringScale1)
                    
                    Circle()
                        .fill(Color(hex: "F5A623").opacity(ringOpacity2))
                        .frame(width: 200, height: 200)
                        .scaleEffect(ringScale2)
                    
                    Circle()
                        .fill(Color(hex: "F5A623").opacity(ringOpacity3))
                        .frame(width: 200, height: 200)
                        .scaleEffect(ringScale3)
                    
                    // Main orb
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    Color(hex: "FBBF5A"),
                                    Color(hex: "F5A623"),
                                    Color(hex: "F08030")
                                ],
                                center: .init(x: 0.35, y: 0.35),
                                startRadius: 0,
                                endRadius: 80
                            )
                        )
                        .frame(width: 160, height: 160)
                        .shadow(
                            color: Color(hex: "F5A623").opacity(0.5),
                            radius: pulse ? 40 : 24
                        )
                        .scaleEffect(pulse ? 1.06 : 1.0)
                        .overlay(
                            Text("🐺")
                                .font(.system(size: 64))
                        )
                }
                .onAppear { startPulse() }
                .onChange(of: vm.appState) { _ in startPulse() }
                
                // Transcript pill
                if !vm.transcript.isEmpty {
                    transcriptPill
                }
                
                // Follow up countdown
                if vm.appState == .followUp {
                    followUpBar
                }
                
                // Waveform (listening state)
                if vm.appState == .listening {
                    WaveformView()
                }
                
                Spacer()
                
                // Dismiss / stop button
                bottomControls
            }
            .padding(.horizontal, 32)
        }
    }
    
    // MARK: - State label
    private var stateLabel: some View {
        VStack(spacing: 4) {
            Text(stateLabelText)
                .font(.custom("Nunito-ExtraBold", size: 22))
                .foregroundColor(Color(hex: "1C1108"))
            
            Text(stateSubText)
                .font(.custom("Nunito", size: 14))
                .foregroundColor(Color(hex: "8B6F52"))
        }
    }
    
    private var stateLabelText: String {
        switch vm.appState {
        case .idle:       return "Hey Ping 👋"
        case .listening:  return "Listening..."
        case .thinking:   return "Thinking..."
        case .responding: return "Fable is speaking"
        case .followUp:   return "Follow-up window"
        }
    }
    
    private var stateSubText: String {
        switch vm.appState {
        case .idle:       return "Tap the mic to talk to Fable"
        case .listening:  return "Say what you need"
        case .thinking:   return "Fable is working on it"
        case .responding: return "Tap to interrupt"
        case .followUp:   return "Keep talking or wait \(vm.followUpSecondsLeft)s"
        }
    }
    
    // MARK: - Transcript pill
    private var transcriptPill: some View {
        Text(vm.transcript)
            .font(.custom("Nunito-SemiBold", size: 14))
            .foregroundColor(Color(hex: "3D2B1A"))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 50))
            .overlay(
                RoundedRectangle(cornerRadius: 50)
                    .stroke(Color(hex: "F0E4D0"), lineWidth: 1.5)
            )
            .shadow(color: .black.opacity(0.06), radius: 8)
            .transition(.scale.combined(with: .opacity))
    }
    
    // MARK: - Follow up bar
    private var followUpBar: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(Color(hex: "F5A623"))
                .frame(width: 8, height: 8)
                .opacity(pulse ? 1.0 : 0.3)
                .animation(.easeInOut(duration: 0.6).repeatForever(), value: pulse)
            
            Text("Follow-up window open")
                .font(.custom("Nunito-Bold", size: 12))
                .foregroundColor(Color(hex: "3D2B1A"))
            
            Spacer()
            
            Text("\(vm.followUpSecondsLeft)s")
                .font(.custom("Nunito-SemiBold", size: 12))
                .foregroundColor(Color(hex: "8B6F52"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(hex: "FFE4CC"))
        .clipShape(RoundedRectangle(cornerRadius: 50))
    }
    
    // MARK: - Bottom controls
    private var bottomControls: some View {
        HStack(spacing: 20) {
            // Stop / interrupt
            if vm.appState == .listening || vm.appState == .responding {
                Button {
                    vm.stopListening()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 14, weight: .semibold))
                        Text("Stop")
                            .font(.custom("Nunito-Bold", size: 14))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 14)
                    .background(Color(hex: "E05252"))
                    .clipShape(RoundedRectangle(cornerRadius: 50))
                    .shadow(color: Color(hex: "E05252").opacity(0.4), radius: 10)
                }
            }
            
            // Tap to talk (idle / follow up)
            if vm.appState == .idle || vm.appState == .followUp {
                Button {
                    vm.startListening()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "mic.fill")
                            .font(.system(size: 14, weight: .semibold))
                        Text("Talk to Fable")
                            .font(.custom("Nunito-Bold", size: 14))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 14)
                    .background(
                        LinearGradient(
                            colors: [Color(hex: "F5A623"), Color(hex: "F08030")],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 50))
                    .shadow(color: Color(hex: "F5A623").opacity(0.4), radius: 10)
                }
            }
        }
        .padding(.bottom, 40)
    }
    
    // MARK: - Pulse animation
    private func startPulse() {
        let isActive = vm.appState == .listening || vm.appState == .responding || vm.appState == .followUp
        
        withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
            pulse = isActive
        }
        
        guard isActive else {
            ringScale1 = 1.0; ringScale2 = 1.0; ringScale3 = 1.0
            ringOpacity1 = 0.15; ringOpacity2 = 0.10; ringOpacity3 = 0.05
            return
        }
        
        withAnimation(.easeOut(duration: 2.0).repeatForever(autoreverses: false)) {
            ringScale1 = 1.6; ringOpacity1 = 0.0
        }
        withAnimation(.easeOut(duration: 2.0).delay(0.5).repeatForever(autoreverses: false)) {
            ringScale2 = 1.6; ringOpacity2 = 0.0
        }
        withAnimation(.easeOut(duration: 2.0).delay(1.0).repeatForever(autoreverses: false)) {
            ringScale3 = 1.6; ringOpacity3 = 0.0
        }
    }
}

// MARK: - Waveform View
struct WaveformView: View {
    @State private var animating = false
    
    private let barCount = 9
    private let delays: [Double] = [0.0, 0.1, 0.2, 0.15, 0.05, 0.25, 0.1, 0.2, 0.0]
    private let heights: [CGFloat] = [8, 20, 28, 16, 24, 12, 22, 18, 10]
    
    var body: some View {
        HStack(alignment: .center, spacing: 4) {
            ForEach(0..<barCount, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(hex: "F5A623"))
                    .frame(width: 4, height: animating ? heights[i] : heights[i] * 0.3)
                    .animation(
                        .easeInOut(duration: 0.6)
                        .repeatForever(autoreverses: true)
                        .delay(delays[i]),
                        value: animating
                    )
            }
        }
        .frame(height: 36)
        .onAppear { animating = true }
    }
}
