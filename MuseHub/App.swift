import SwiftUI

@main
struct MuseHubApp: App {
    @StateObject private var store = AccountStore()
    @StateObject private var project = ProjectHubStore()
    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(store).environmentObject(project)
                #if targetEnvironment(simulator)
                .onAppear {
                    if ProcessInfo.processInfo.arguments.contains("--check-launch") {
                        DispatchQueue.main.async {
                            FileHandle.standardOutput.write(Data("MuseHub-ready\n".utf8))
                        }
                    }
                }
                #endif
        }
    }
}
