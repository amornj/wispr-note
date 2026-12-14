import SwiftUI

@main struct WisprNoteApp: App {
    @StateObject private var model = AppModel()
    var body: some Scene {
        WindowGroup {
            WorkspaceView().environmentObject(model).preferredColorScheme(.dark)
                .onOpenURL { url in
                    if url.scheme == "wisprnote", url.host == "keyboard" {
                        NotificationCenter.default.post(name: .showKeyboardSetup, object: nil)
                    }
                }
        }
    }
}
extension Notification.Name { static let showKeyboardSetup = Notification.Name("showKeyboardSetup") }

