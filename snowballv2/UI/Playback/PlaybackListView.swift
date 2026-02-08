//
//  PlaybackListView.swift
//  snowballv2
//
//  錄影片段列表 UI
//

import SwiftUI

struct PlaybackListView: View {
    let cameraId: String
    let nvrClient: NVRClient
    @Binding var isPresented: Bool
    
    @State private var recordings: [Recording] = []
    @State private var isLoading = false
    @State private var error: String?
    @State private var selectedDate = Date()
    @State private var selectedRecording: Recording?
    
    private let calendar = Calendar.current
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Date Picker
                datePickerSection
                
                Divider()
                
                // Recordings List
                if isLoading {
                    Spacer()
                    ProgressView("載入中...")
                        .padding()
                    Spacer()
                } else if let error = error {
                    Spacer()
                    VStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.largeTitle)
                            .foregroundColor(.orange)
                        Text(error)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                        Button("重試") {
                            Task { await loadRecordings() }
                        }
                        .buttonStyle(.bordered)
                    }
                    Spacer()
                } else if recordings.isEmpty {
                    Spacer()
                    VStack(spacing: 12) {
                        Image(systemName: "video.slash")
                            .font(.largeTitle)
                            .foregroundColor(.gray)
                        Text("此日期沒有錄影")
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                } else {
                    recordingsList
                }
            }
            .navigationTitle("📹 錄影回放")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("關閉") {
                        isPresented = false
                    }
                }
            }
            .sheet(item: $selectedRecording) { recording in
                PlaybackPlayerView(recording: recording, nvrClient: nvrClient)
            }
        }
        .task {
            await loadRecordings()
        }
        .onChange(of: selectedDate) { _ in
            Task { await loadRecordings() }
        }
    }
    
    // MARK: - Date Picker Section
    
    private var datePickerSection: some View {
        VStack(spacing: 8) {
            DatePicker(
                "選擇日期",
                selection: $selectedDate,
                in: ...Date(),
                displayedComponents: .date
            )
            .datePickerStyle(.compact)
            .padding(.horizontal)
            .padding(.vertical, 8)
            
            // Quick date buttons
            HStack(spacing: 12) {
                quickDateButton("今天", date: Date())
                quickDateButton("昨天", date: calendar.date(byAdding: .day, value: -1, to: Date())!)
                quickDateButton("前天", date: calendar.date(byAdding: .day, value: -2, to: Date())!)
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .background(Color(.systemGroupedBackground))
    }
    
    private func quickDateButton(_ title: String, date: Date) -> some View {
        Button(action: {
            selectedDate = date
        }) {
            Text(title)
                .font(.subheadline)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(calendar.isDate(selectedDate, inSameDayAs: date) ? Color.blue : Color(.tertiarySystemFill))
                .foregroundColor(calendar.isDate(selectedDate, inSameDayAs: date) ? .white : .primary)
                .cornerRadius(16)
        }
    }
    
    // MARK: - Recordings List
    
    private var recordingsList: some View {
        List(recordings) { recording in
            RecordingRow(recording: recording)
                .contentShape(Rectangle())
                .onTapGesture {
                    selectedRecording = recording
                }
        }
        .listStyle(.insetGrouped)
    }
    
    // MARK: - Loading
    
    private func loadRecordings() async {
        isLoading = true
        error = nil
        
        let startOfDay = calendar.startOfDay(for: selectedDate)
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay)!
        
        let start = Int(startOfDay.timeIntervalSince1970)
        let end = Int(endOfDay.timeIntervalSince1970)
        
        do {
            recordings = try await nvrClient.fetchRecordings(cameraId: cameraId, start: start, end: end)
        } catch {
            self.error = error.localizedDescription
            recordings = []
        }
        
        isLoading = false
    }
}

// MARK: - Recording Row

struct RecordingRow: View {
    let recording: Recording
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(recording.formattedStartTime)
                    .font(.headline)
                
                HStack(spacing: 8) {
                    Label(recording.formattedDuration, systemImage: "clock")
                    Label(recording.formattedSize, systemImage: "doc")
                }
                .font(.caption)
                .foregroundColor(.secondary)
            }
            
            Spacer()
            
            Image(systemName: "play.circle.fill")
                .font(.title2)
                .foregroundColor(.blue)
        }
        .padding(.vertical, 4)
    }
}
