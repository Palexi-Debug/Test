import SwiftUI

@main
struct SchulportalApp: App {
    @StateObject private var model = AppModel()
    @StateObject private var lock = AppLock()
    @StateObject private var ap = Appearance()
    @StateObject private var layout = DashboardLayout()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Group {
                if model.creds == nil {
                    LoginView()
                } else {
                    RootView()
                }
            }
            .environmentObject(model)
            .environmentObject(lock)
            .environmentObject(ap)
            .environmentObject(layout)
            .tint(ap.accent)
            .preferredColorScheme(ap.mode.scheme)
            .overlay {
                if lock.locked, model.creds != nil {
                    LockView().environmentObject(lock)
                }
            }
            .onChange(of: phase) { p in
                if p == .background { lock.didEnterBackground() }
                if p == .active {
                    lock.didBecomeActive()
                    if model.creds != nil { Task { await model.refresh() } }
                }
            }
        }
    }
}
