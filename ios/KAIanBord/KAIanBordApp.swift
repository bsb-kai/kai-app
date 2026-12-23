import SwiftUI

@main
struct KAIanBordApp: App {
    @StateObject private var zustand: Zustand
    @Environment(\.scenePhase) private var phase

    init() {
        if CommandLine.arguments.contains("-zuruecksetzen") {      // nur für Prüfungen
            Schluesselbund().loeschen()
            try? FileManager.default.removeItem(at: Ablage().ordner)
        }
        _zustand = StateObject(wrappedValue: Zustand())
    }

    var body: some Scene {
        WindowGroup {
            Wurzel()
                .environmentObject(zustand)
                .tint(Farbe.primaer)
                .task(id: phase) {
                    guard phase == .active else { return }
                    while !Task.isCancelled {
                        await zustand.abgleichen()
                        // ohne Netz häufiger nachsehen, damit Wartendes schnell hinausgeht
                        try? await Task.sleep(nanoseconds: (zustand.ohneNetz ? 5 : 20) * 1_000_000_000)
                    }
                }
        }
    }
}
