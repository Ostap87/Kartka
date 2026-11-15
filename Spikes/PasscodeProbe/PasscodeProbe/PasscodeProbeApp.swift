// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code.

import SwiftUI

@main
struct PasscodeProbeApp: App {
    @State private var model = ProbeModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
        }
    }
}
