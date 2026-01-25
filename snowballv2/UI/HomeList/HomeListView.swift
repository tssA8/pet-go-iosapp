//
//  HomeListView.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import SwiftUI

struct HomeListView: View {
    @StateObject var viewModel: HomeListViewModel
    @EnvironmentObject var container: AppContainer

    var body: some View {
        NavigationView {
            List(viewModel.homes) { home in
                NavigationLink(destination: RoomListView(
                    viewModel: container.makeRoomListViewModel(homeID: home.id),
                    makeCameraDetailViewModel: { camera in
                        container.makeCameraDetailViewModel(camera: camera)
                    }
                )) {
                    Text(home.name)
                        .foregroundColor(.primary) // Ensure visibility
                }
            }
            .navigationTitle("Homes")
            .onAppear {
                viewModel.onAppear()
            }
            .overlay {
                if let error = viewModel.error {
                    Text("Error: \(error)")
                        .foregroundColor(.red)
                }
            }
            .onAppear {
                viewModel.onAppear()
            }
            .overlay {
                if let error = viewModel.error {
                    Text("Error: \(error)")
                        .foregroundColor(.red)
                }
            }
        }
    }
}
