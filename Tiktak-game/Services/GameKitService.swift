//
//  GameKitService.swift
//  Tiktak-game
//

import Foundation
import Combine
import GameKit
import UIKit

@MainActor
final class GameKitService: NSObject, ObservableObject {
    @Published var isAuthenticated = false
    @Published var authViewController: UIViewController?
    @Published var activeMatch: GKMatch?
    @Published var playerIDs: [String] = []
    @Published var connectionMessage = "Sign in to Game Center to continue."

    var localPlayerID: String {
        GKLocalPlayer.local.gamePlayerID
    }

    func authenticatePlayer() {
        let localPlayer = GKLocalPlayer.local
        localPlayer.authenticateHandler = { [weak self] viewController, error in
            guard let self else { return }

            if let viewController {
                self.authViewController = viewController
                return
            }

            if let error {
                self.isAuthenticated = false
                self.connectionMessage = "Authentication failed: \(error.localizedDescription)"
                return
            }

            self.authViewController = nil
            self.isAuthenticated = localPlayer.isAuthenticated
            localPlayer.register(self)
            self.connectionMessage = localPlayer.isAuthenticated
                ? "Connected to Game Center."
                : "Not authenticated in Game Center."
        }
    }

    func makeMatchRequest(playerGroup: Int) -> GKMatchRequest {
        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 2
        request.playerGroup = playerGroup
        return request
    }

    func attachMatch(_ match: GKMatch) {
        activeMatch = match
        match.delegate = self
        updatePlayersList()
    }

    func leaveMatch() {
        activeMatch?.disconnect()
        activeMatch?.delegate = nil
        activeMatch = nil
        playerIDs = []
        connectionMessage = "Session ended."
    }

    func send(_ payload: MatchPayload) {
        guard let activeMatch else { return }

        do {
            let encoded = try JSONEncoder().encode(payload)
            try activeMatch.sendData(toAllPlayers: encoded, with: .reliable)
        } catch {
            connectionMessage = "Failed to send update: \(error.localizedDescription)"
        }
    }

    var allPlayersConnected: Bool {
        guard let activeMatch else { return false }
        return activeMatch.expectedPlayerCount == 0 && playerIDs.count == 2
    }

    func opponentPlayerID() -> String? {
        playerIDs.first(where: { $0 != localPlayerID })
    }

    private func updatePlayersList() {
        guard let activeMatch else {
            playerIDs = []
            return
        }

        var ids = activeMatch.players.map(\.gamePlayerID)
        ids.append(localPlayerID)
        playerIDs = Array(Set(ids)).sorted()

        if activeMatch.expectedPlayerCount == 0 {
            connectionMessage = "Opponent connected."
        } else {
            connectionMessage = "Waiting for opponent..."
        }
    }
}

extension GameKitService: GKMatchDelegate {
    nonisolated func match(_ match: GKMatch, didReceive data: Data, fromRemotePlayer player: GKPlayer) {
        Task { @MainActor in
            NotificationCenter.default.post(
                name: .didReceiveMatchData,
                object: MatchDataEnvelope(data: data, senderID: player.gamePlayerID)
            )
        }
    }

    nonisolated func match(_ match: GKMatch, player: GKPlayer, didChange state: GKPlayerConnectionState) {
        Task { @MainActor in
            updatePlayersList()
            if state == .disconnected {
                connectionMessage = "Opponent disconnected."
            }
        }
    }

    nonisolated func match(_ match: GKMatch, didFailWithError error: Error?) {
        Task { @MainActor in
            if let error {
                connectionMessage = "Match error: \(error.localizedDescription)"
            }
        }
    }
}

extension GameKitService: GKLocalPlayerListener {}

struct MatchDataEnvelope {
    let data: Data
    let senderID: String
}

extension Notification.Name {
    static let didReceiveMatchData = Notification.Name("didReceiveMatchData")
}
