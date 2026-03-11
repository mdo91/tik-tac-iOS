//
//  MatchmakerSheet.swift
//  Tiktak-game
//

import SwiftUI
import GameKit

struct MatchmakerSheet: UIViewControllerRepresentable {
    let request: GKMatchRequest
    let onCancel: () -> Void
    let onMatchFound: (GKMatch) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onCancel: onCancel, onMatchFound: onMatchFound)
    }

    func makeUIViewController(context: Context) -> GKMatchmakerViewController {
        let controller = GKMatchmakerViewController(matchRequest: request)!
        controller.matchmakerDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: GKMatchmakerViewController, context: Context) {}
}

final class Coordinator: NSObject, GKMatchmakerViewControllerDelegate {
    private let onCancel: () -> Void
    private let onMatchFound: (GKMatch) -> Void

    init(onCancel: @escaping () -> Void, onMatchFound: @escaping (GKMatch) -> Void) {
        self.onCancel = onCancel
        self.onMatchFound = onMatchFound
    }

    func matchmakerViewControllerWasCancelled(_ viewController: GKMatchmakerViewController) {
        viewController.dismiss(animated: true)
        onCancel()
    }

    func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFailWithError error: Error) {
        viewController.dismiss(animated: true)
        onCancel()
    }

    func matchmakerViewController(_ viewController: GKMatchmakerViewController, didFind match: GKMatch) {
        viewController.dismiss(animated: true)
        onMatchFound(match)
    }
}
