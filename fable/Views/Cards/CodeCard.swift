//
//  CodeCard.swift
//  fable
//
//  Created by Sahanon Phisetpakasit on 8/3/2569 BE.
//

import SwiftUI

// MARK: - Code Card

struct CodeCard: View {
    let title: String?
    let block: CodeBlock
    @State private var copied = false
    
    var body: some View {
        CardContainer(
            icon: "⌨️",
            iconBackground: Color(hex: "1E1108"),
            title: title ?? block.language.capitalized,
            subtitle: copied ? "Copied!" : "Tap to copy"
        ) {
            ZStack(alignment: .topTrailing) {
                // Code block
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(block.code)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(Color(hex: "E8D5B0"))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
                .background(Color(hex: "1E1108"))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                
                // Copy button
                Button {
                    UIPasteboard.general.string = block.code
                    withAnimation { copied = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        withAnimation { copied = false }
                    }
                } label: {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(copied ? Color(hex: "3A9E6E") : Color(hex: "8B6F52"))
                        .padding(8)
                        .background(Color(hex: "2E2010"))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .padding(8)
            }
        }
    }
}
