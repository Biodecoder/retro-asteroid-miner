import SwiftUI

@main
struct RetroAsteroidMinerApp: App {
    @StateObject private var viewModel = GameViewModel()

    var body: some Scene {
        WindowGroup("Retro Asteroid Miner") {
            GameRootView(viewModel: viewModel)
                .frame(minWidth: 900, minHeight: 620)
        }
        .defaultSize(width: 960, height: 640)
    }
}
