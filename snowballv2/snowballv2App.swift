//
//  snowballv2App.swift
//  snowballv2
//
//  Created by 曾國軒 on 2026/1/25.
//

import SwiftUI

@main
struct snowballv2App: App {
    @StateObject private var container = AppContainer()

    var body: some Scene {
        WindowGroup {
            HomeListView(viewModel: container.makeHomeListViewModel())
                .environmentObject(container)
        }
    }
}
