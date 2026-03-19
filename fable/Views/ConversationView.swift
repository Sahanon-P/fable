//
//  ConversationView.swift
//  fable
//
//  Created by Sahanon Phisetpakasit on 8/3/2569 BE.
//

import SwiftUI

// MARK: - Main Conversation View

struct ConversationView: View {
    @ObservedObject var vm: FableViewModel
    @State private var typedText = ""
    @State private var dotsAnimating = false
    @Namespace private var bottomID
    
    var body: some View {
        ZStack(alignment: .bottom) {
            // Background
            Color(hex: "FFF8EE").ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Header
                headerView
                
                // Messages
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 14) {
                            ForEach(vm.messages) { message in
                                MessageRow(message: message)
                            }
                            
                            // Live transcript while listening
                            if vm.appState == .listening && !vm.transcript.isEmpty {
                                liveTranscriptBubble
                            }
                            
                            // Loading bubble while waiting for or playing response
                            if vm.appState == .thinking || vm.appState == .responding {
                                thinkingIndicator
                            }
                            
                            // Spacer for bottom bar
                            Color.clear
                                .frame(height: 90)
                                .id(bottomID)
                        }
                        .padding(.horizontal, 18)
                        .padding(.top, 8)
                    }
                    .onChange(of: vm.messages.count) { _ in
                        withAnimation {
                            proxy.scrollTo(bottomID, anchor: .bottom)
                        }
                    }
                    .onChange(of: vm.transcript) { _ in
                        withAnimation {
                            proxy.scrollTo(bottomID, anchor: .bottom)
                        }
                    }
                    .onChange(of: vm.appState) { _ in
                        withAnimation {
                            proxy.scrollTo(bottomID, anchor: .bottom)
                        }
                    }
                }
                
                Spacer(minLength: 0)
            }
            
            // Bottom bar
            bottomBar
        }
        .task { await vm.requestPermissions() }
        .alert("Oops", isPresented: .constant(vm.error != nil)) {
            Button("OK") { vm.dismissError() }
        } message: {
            Text(vm.error ?? "")
        }
    }
    
    // MARK: - Header
    private var headerView: some View {
        HStack {
            HStack(spacing: 10) {
                // Avatar
                ZStack(alignment: .bottomTrailing) {
                    Circle()
                        .fill(LinearGradient(
                            colors: [Color(hex: "F5A623"), Color(hex: "F08030")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .frame(width: 42, height: 42)
                        .overlay(Text("🐺").font(.system(size: 20)))
                        .shadow(color: Color(hex: "F5A623").opacity(0.4), radius: 8)
                    
                    Circle()
                        .fill(vm.isGatewayOnline ? Color(hex: "3A9E6E") : Color.gray)
                        .frame(width: 10, height: 10)
                        .overlay(Circle().stroke(Color(hex: "FFF8EE"), lineWidth: 2))
                }
                
                VStack(alignment: .leading, spacing: 1) {
                    Text("Fable")
                        .font(.custom("Nunito-ExtraBold", size: 18))
                        .foregroundColor(Color(hex: "1C1108"))
                    Text(vm.isGatewayOnline ? "M2 Gateway · Online" : "Gateway Offline")
                        .font(.custom("Nunito", size: 11))
                        .foregroundColor(Color(hex: "8B6F52"))
                }
            }
            
            Spacer()
            
            Button {
                vm.clearConversation()
            } label: {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(Color(hex: "8B6F52"))
                    .frame(width: 36, height: 36)
                    .background(Color(hex: "FFE4CC"))
                    .clipShape(Circle())
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(Color(hex: "FFF8EE"))
    }
    
    // MARK: - Live transcript bubble
    private var liveTranscriptBubble: some View {
        HStack {
            Spacer()
            Text(vm.transcript)
                .font(.custom("Nunito-SemiBold", size: 14))
                .foregroundColor(Color(hex: "1C1108"))
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color(hex: "F5A623").opacity(0.7))
                .clipShape(RoundedRectangle(cornerRadius: 18))
        }
    }
    
    // MARK: - Thinking indicator
    private var thinkingIndicator: some View {
        HStack(spacing: 8) {
            Text("🐺")
                .frame(width: 28, height: 28)
                .background(
                    LinearGradient(
                        colors: [Color(hex: "F5A623"), Color(hex: "F08030")],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )
                .clipShape(Circle())

            HStack(spacing: 4) {
                ForEach(0..<3) { i in
                    Circle()
                        .fill(Color(hex: "8B6F52"))
                        .frame(width: 6, height: 6)
                        .scaleEffect(dotsAnimating ? 1.0 : 0.5)
                        .opacity(dotsAnimating ? 0.9 : 0.3)
                        .animation(
                            .easeInOut(duration: 0.5)
                                .repeatForever(autoreverses: true)
                                .delay(Double(i) * 0.18),
                            value: dotsAnimating
                        )
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(Color(hex: "F0E4D0"), lineWidth: 1.5)
            )
            .onAppear  { dotsAnimating = true  }
            .onDisappear { dotsAnimating = false }

            Spacer()
        }
    }
    
    // MARK: - Bottom bar
    private var bottomBar: some View {
        HStack(spacing: 10) {
            // Mic button — hold to talk, release to send
            ZStack {
                Circle()
                    .fill(
                        vm.appState == .listening
                        ? LinearGradient(colors: [Color(hex: "E05252"), Color(hex: "C03030")],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                        : LinearGradient(colors: [Color(hex: "F5A623"), Color(hex: "F08030")],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .frame(width: 52, height: 52)
                    .shadow(
                        color: (vm.appState == .listening
                            ? Color(hex: "E05252")
                            : Color(hex: "F5A623")).opacity(0.45),
                        radius: 10
                    )

                Image(systemName: vm.appState == .listening ? "waveform" : "mic.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.white)
            }
            .scaleEffect(vm.appState == .listening ? 1.12 : 1.0)
            .animation(.spring(response: 0.3), value: vm.appState)
            .onLongPressGesture(minimumDuration: 0.1, maximumDistance: 40, pressing: { isPressing in
                if isPressing {
                    if vm.appState == .idle || vm.appState == .followUp {
                        vm.startListening()
                    }
                } else {
                    if vm.appState == .listening {
                        vm.stopListening()
                    }
                }
            }, perform: {})
            .disabled(vm.appState == .thinking || vm.appState == .responding)
            
            // Text input
            TextField("Or type to Fable...", text: $typedText)
                .font(.custom("Nunito-Medium", size: 14))
                .foregroundColor(Color(hex: "1C1108"))
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 26))
                .overlay(
                    RoundedRectangle(cornerRadius: 26)
                        .stroke(Color(hex: "F0E4D0"), lineWidth: 1.5)
                )
                .disabled(vm.appState == .thinking || vm.appState == .responding)
            
            // Send button
            Button {
                guard !typedText.isEmpty else { return }
                vm.sendTyped(typedText)
                typedText = ""
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(typedText.isEmpty ? Color(hex: "8B6F52") : .white)
                    .frame(width: 42, height: 42)
                    .background(
                        typedText.isEmpty
                        ? Color(hex: "FFE4CC")
                        : Color(hex: "F5A623")
                    )
                    .clipShape(Circle())
            }
            .disabled(typedText.isEmpty)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .padding(.bottom, 8)
        .background(
            Color(hex: "FFF8EE")
                .shadow(color: .black.opacity(0.06), radius: 12, y: -4)
        )
    }
}

// MARK: - Hex color extension
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255
        let g = Double((int >> 8)  & 0xFF) / 255
        let b = Double(int & 0xFF)         / 255
        self.init(red: r, green: g, blue: b)
    }
}
