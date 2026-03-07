//
//  fableApp.swift
//  fable
//
//  Created by Sahanon Phisetpakasit on 8/3/2569 BE.
//

import SwiftUI

@main
struct fableApp: App {
    let persistenceController = PersistenceController.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
        }
    }
}
