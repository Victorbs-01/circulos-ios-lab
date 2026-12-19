import SwiftUI
import AppKit

@main
struct CounterApp: App {
    private let version = "Versión A"
    @State private var count = 0

    var body: some Scene {
        Window("Counter", id: "counter") {
            VStack(spacing: 16) {
                Text(verbatim: version).font(.title)
                Text(verbatim: "\(count)").font(.largeTitle.monospacedDigit())
                Button("Sumar") { count += 1 }
            }
            .frame(width: 320, height: 220)
            .onAppear {
                guard CommandLine.arguments.contains("--probe") else { return }
                print("START pid=\(ProcessInfo.processInfo.processIdentifier) \(version)")
                fflush(stdout)
                NSApp.activate(ignoringOtherApps: true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { inspectWindow() }
            }
        }
        .windowResizability(.contentSize)
    }

    // Observe our own window independently of XCTest and screen recording permissions.
    @MainActor private func inspectWindow() {
        guard let window = NSApp.windows.first(where: { $0.title == "Counter" && $0.isVisible }),
              window.screen != nil, window.occlusionState.contains(.visible),
              let view = window.contentView else {
            print("No visible Counter window")
            exit(1)
        }
        print("WINDOW number=\(window.windowNumber) visible=true frame=\(window.frame) \(version) count=\(count)")
        if let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "initial.png"))
        }
        exit(0)
    }
}
