import SwiftUI

@main
struct MechaSnippetApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var state = AppState.shared
    /// Desde el 11-dic-2026 el menú de snippets vive en el Mirador (ClaudeUsageBar) y las
    /// tijeras no ocupan lugar en la barra. Para volver a verlas:
    /// open -g "mechasnippet://icono" (o defaults write io.github.pablosilvabravo.mechasnippet mostrarIcono -bool true)
    @AppStorage("mostrarIcono") private var mostrarIcono = false

    var body: some Scene {
        MenuBarExtra("Mecha Snippet", systemImage: "scissors", isInserted: $mostrarIcono) {
            Button("Buscar snippet  (//)") { state.showPanel() }
            Divider()
            Button("Nuevo snippet…") { state.showQuickAdd() }
            Button("Gestionar snippets…") { state.showManager() }
            Button("Recargar") { state.reload() }
            Button(state.paused ? "Reanudar detección" : "Pausar detección") { state.togglePause() }
            Toggle("Iniciar al abrir sesión", isOn: Binding(
                get: { state.launchAtLogin },
                set: { _ in state.toggleLaunchAtLogin() }
            ))
            Divider()
            Button("Salir de Mecha Snippet") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }
        .menuBarExtraStyle(.menu)
    }
}
