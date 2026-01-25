//
//  RoomListView.swift
//  snowballv2
//
//  Created by Artificial Intelligence on 2026/01/25.
//

import SwiftUI

struct RoomListView: View {
    @StateObject var viewModel: RoomListViewModel
    // Check if we need a factory closure for navigation
    // This part is tricky in pure SwiftUI without a Coordinator.
    // We'll rely on AppContainer passing a closure or EnvironmentObject, 
    // or just inject the container for simplicity in this MVP.
    // Better pattern: Closure injection.
    
    var makeCameraDetailViewModel: (CameraEntity) -> CameraDetailViewModel

    var body: some View {
        List {
            ForEach(viewModel.rooms) { room in
                Section(header: Text(room.name)) {
                    let cameras = viewModel.cameras(in: room)
                    if cameras.isEmpty {
                        Text("No cameras")
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(cameras) { camera in
                            NavigationLink(destination: CameraDetailView(viewModel: makeCameraDetailViewModel(camera))) {
                                label(for: camera)
                            }
                        }
                    }
                }
            }
            
            // Handle cameras without a room?
            let unassignedCameras = viewModel.accessories.filter { $0.roomID == nil }
            if !unassignedCameras.isEmpty {
                Section(header: Text("Unassigned")) {
                    ForEach(unassignedCameras) { camera in
                        NavigationLink(destination: CameraDetailView(viewModel: makeCameraDetailViewModel(camera))) {
                            label(for: camera)
                        }
                    }
                }
            }
        }
        .navigationTitle("Rooms")
        .onAppear {
            viewModel.onAppear()
        }
    }
    
    private func label(for camera: CameraEntity) -> some View {
        HStack {
            Image(systemName: "video.fill")
            Text(camera.name)
        }
    }
}
