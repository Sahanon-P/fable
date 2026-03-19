//
//  ContentView.swift
//  fable
//
//  Created by Sahanon Phisetpakasit on 8/3/2569 BE.
//

import SwiftUI

// MARK: - Content View
// Root view — switches between Conversation and Orb based on app state

struct ContentView: View {
    @StateObject private var vm = FableViewModel()

    var body: some View {
        ConversationView(vm: vm)
            .onAppear {
                Task { await vm.checkGateway() }
            }
    }
}

// MARK: - Preview
#Preview {
    ContentView()
}
