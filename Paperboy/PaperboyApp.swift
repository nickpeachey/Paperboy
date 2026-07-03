//
//  PaperboyApp.swift
//  Paperboy
//
//  SwiftUI application entry point for "Delivery Rush".
//

import SwiftUI
import SwiftData

@main
struct PaperboyApp: App {

    /// Shared SwiftData container persisting the single player profile and per-route records.
    /// Persistence is local-first (offline gameplay). The schema is CloudKit-compatible so an
    /// iCloud/CloudKit configuration can be layered on once the container entitlement is enabled.
    let modelContainer: ModelContainer = {
        let schema = Schema([PlayerProfile.self, RouteRecord.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            // Fall back to an in-memory store so the game is always playable.
            let memory = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            return try! ModelContainer(for: schema, configurations: [memory])
        }
    }()

    init() {
        // Kick off Game Center authentication as early as possible.
        GameCenterManager.shared.authenticate()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(modelContainer)
    }
}
