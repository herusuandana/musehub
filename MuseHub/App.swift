import SwiftUI

@main
struct MuseHubApp: App {
    @StateObject private var store = AccountStore()
    var body: some Scene { WindowGroup { RootView().environmentObject(store) } }
}
