# Snowball v2 - iOS HomeKit Architecture Demo

This project demonstrates a robust iOS application architecture integrating **HomeKit**, **Clean Architecture**, **MVVM**, and **Dependency Injection**. It also features a modular **AI Analysis** layer.

## 🏗 Architecture

The app follows a strict unidirectional data flow:
**View** ➔ **ViewModel** ➔ **UseCase** ➔ **Repository** ➔ **DataService**

*   **Domain**: Pure Swift logic (Entities, UseCases, Repositories Protocols).
*   **Data**: Implementation details (HomeKit Service, Concrete Repositories).
*   **UI**: SwiftUI Views and ViewModels.
*   **DI**: `AppContainer` for dependency injection.

## 🚀 Getting Started

### Prerequisites
*   Xcode 15+
*   iOS 16+ Device (Simulators are **not** recommended for HomeKit).
*   An active Apple Developer Account (for HomeKit entitlement).

### Setup Instructions

1.  **Clone the repository**.
2.  **Configure Signing**:
    *   Open `snowballv2.xcodeproj`.
    *   Select the `snowballv2` target.
    *   Go to **Signing & Capabilities**.
    *   Select your Development Team.
    *   Ensure the **HomeKit** capability is listed.
3.  **Check Permissions**:
    *   Go to the **Info** tab.
    *   Ensure `Privacy - HomeKit Usage Description` is present.
4.  **Run on Device**:
    *   Connect your iPhone.
    *   Build and Run (`Cmd + R`).
    *   Grant HomeKit permissions when prompted.

## ⚠️ Known Limitations & Troubleshooting

*   **Simulator Support**: HomeKit data is often missing or stale on Simulators. Camera streaming generally works **only on real devices**.
*   **Live Streaming**: The `CameraStreamView` is an integration point. Detailed streaming capability depends on the specific camera hardware and network environment (HomeKit Secure Video limits).
*   **AI Feature**: The `CoreMLAnalyzer` is currently a **Mock**. To enable real AI:
    1.  Import your CoreML model (`.mlmodel`).
    2.  Update `CoreMLAnalyzer.swift` to invoke the model.

## 📁 Project Structure

```
snowballv2/
├── Domain/         # Business Rules (Entities, UseCases)
├── Data/           # Data Access (HomeKitService, Repositories)
├── UI/             # Presentation (Views, ViewModels)
├── DI/             # Dependency Injection (AppContainer)
└── AI/             # Object Detection Module
```
