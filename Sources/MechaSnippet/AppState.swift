import SwiftUI
import AppKit
import MechaSnippetCore

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    let store: SnippetStore
    @Published var paused = false
    @Published var launchAtLogin = LoginItem.isEnabled

    private lazy var panel = SearchPanel()
    private var managerWindow: NSWindow?
    private var quickAddWindow: NSWindow?
    private var onboardingWindow: NSWindow?
    private var hotkey: HotkeyMonitor!

    private init() {
        Paths.seedIfNeeded()
        try? FileManager.default.removeItem(at: Paths.pausedMarkerURL)  // la pausa no sobrevive a un reinicio
        store = SnippetStore(fileURL: Paths.snippetsURL)
        hotkey = HotkeyMonitor { [weak self] in self?.onTrigger() }
        hotkey.start()
        startPermissionWatcher()
    }

    /// Si el tap no se pudo crear (faltaba el permiso al arrancar), reintenta
    /// cada 2s en cuanto el usuario concede Monitoreo de entrada, sin tener que
    /// reiniciar la app.
    private func startPermissionWatcher() {
        Task { @MainActor [weak self] in
            while let self, !self.hotkey.isActive {
                if Permissions.inputMonitoring { self.hotkey.start() }
                if self.hotkey.isActive { break }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func onTrigger() {
        guard !paused else { return }
        hotkey.suspended = true
        showPanel()
    }

    /// Crea (o reusa) una NSWindow que hostea una vista SwiftUI. Permite abrir
    /// las ventanas programáticamente desde el menú o los disparadores de debug.
    private func makeWindow<V: View>(
        title: String, view: V, width: CGFloat, height: CGFloat, resizable: Bool
    ) -> NSWindow {
        let style: NSWindow.StyleMask = resizable
            ? [.titled, .closable, .miniaturizable, .resizable]
            : [.titled, .closable]
        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: style, backing: .buffered, defer: false
        )
        w.title = title
        w.contentView = NSHostingView(rootView: view)
        w.center()
        w.isReleasedWhenClosed = false
        return w
    }

    func showPanel() {
        guard !paused else { return }
        panel.present(
            store: store,
            onInsert: { [weak self] s in self?.insert(s) },
            onClose: { [weak self] in self?.onPanelClose() }
        )
    }

    /// Pega tras un pequeño retardo (para que el foco vuelva a la app anterior) y
    /// RECIÉN AHÍ reactiva el listener, para que el Cmd+V sintético no reactive la
    /// detección de '//' ni se coma el próximo disparador.
    func insert(_ s: Snippet) {
        let content = s.content
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            Inserter.insert(content)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                self?.hotkey.reset()
                self?.hotkey.suspended = false
            }
        }
    }

    private func onPanelClose() {
        hotkey.reset()
        hotkey.suspended = false
    }

    func showManager() {
        NSApp.activate(ignoringOtherApps: true)
        if managerWindow == nil {
            managerWindow = makeWindow(
                title: "Mecha Snippet", view: ManagerView(store: store),
                width: 760, height: 480, resizable: true
            )
        }
        managerWindow?.makeKeyAndOrderFront(nil)
    }

    func showQuickAdd() {
        NSApp.activate(ignoringOtherApps: true)
        quickAddWindow?.close()
        let w = makeWindow(
            title: "Nuevo snippet",
            view: QuickAddView(store: store, onDismiss: { [weak self] in
                self?.quickAddWindow?.close()
            }),
            width: 380, height: 240, resizable: false
        )
        quickAddWindow = w
        w.makeKeyAndOrderFront(nil)
    }

    func showOnboarding() {
        NSApp.activate(ignoringOtherApps: true)
        if onboardingWindow == nil {
            onboardingWindow = makeWindow(
                title: "Bienvenido a Mecha Snippet", view: OnboardingView(),
                width: 480, height: 380, resizable: false
            )
        }
        onboardingWindow?.makeKeyAndOrderFront(nil)
    }

    /// True si falta algún permiso (para mostrar el onboarding al arrancar).
    var needsPermissions: Bool {
        !Permissions.accessibility || !Permissions.inputMonitoring
    }

    var hotkeyActive: Bool { hotkey.isActive }

    /// Dispara los diálogos del sistema para ambos permisos. Hace que la app
    /// aparezca en las listas de Ajustes para que el usuario solo active el toggle.
    func requestPermissions() {
        Permissions.requestInputMonitoring()
        Permissions.promptAccessibility()
    }

    func togglePause() {
        paused.toggle()
        hotkey.enabled = !paused
        // El Mirador lee esta marca para ofrecer «Pausar» o «Reanudar»
        if paused {
            FileManager.default.createFile(atPath: Paths.pausedMarkerURL.path, contents: Data())
        } else {
            try? FileManager.default.removeItem(at: Paths.pausedMarkerURL)
        }
    }

    /// Órdenes del Mirador (11-dic-2026): mechasnippet://buscar | nuevo | gestionar |
    /// recargar | pausar | icono | pegar/<nombre del snippet>.
    func handle(_ url: URL) {
        guard url.scheme == "mechasnippet" else { return }
        switch url.host ?? "" {
        case "buscar": showPanel()
        case "nuevo": showQuickAdd()
        case "gestionar": showManager()
        case "recargar": reload()
        case "pausar": togglePause()
        case "icono":
            let d = UserDefaults.standard
            d.set(!d.bool(forKey: "mostrarIcono"), forKey: "mostrarIcono")
        case "pegar":
            let path = URLComponents(url: url, resolvingAgainstBaseURL: false)?.path ?? ""
            paste(named: String(path.dropFirst()))
        default:
            NSLog("[mecha] orden desconocida: \(url.absoluteString)")
        }
    }

    /// Pega un snippet elegido en el menú del Mirador en la app que tiene el cursor. A
    /// diferencia de `insert`, no hay '//' que borrar. Pega aunque la detección esté en
    /// pausa: es un clic a propósito.
    func paste(named name: String) {
        var found = store.snippets.first { $0.name == name }
        if found == nil {
            store.load()
            found = store.snippets.first { $0.name == name }
        }
        guard let s = found else {
            NSLog("[mecha] no existe el snippet pedido")
            return
        }
        hotkey.suspended = true
        // 0,4 s: que el menú del Mirador termine de cerrarse antes del Cmd+V; con menos, el
        // pegado se perdió en las pruebas del 11-dic-2026 aunque la orden había llegado.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            Inserter.insert(s.content, backspaces: 0)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                self?.hotkey.reset()
                self?.hotkey.suspended = false
            }
        }
    }

    func toggleLaunchAtLogin() {
        if launchAtLogin { LoginItem.disable() } else { LoginItem.enable() }
        launchAtLogin = LoginItem.isEnabled
    }

    func reload() { store.load() }
}
