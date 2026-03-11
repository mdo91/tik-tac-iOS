//
//  GameViewModel.swift
//  Tiktak-game
//

import Foundation
import Combine
import GameKit
import MultipeerConnectivity

@MainActor
final class GameViewModel: ObservableObject {
    struct StatusBadge: Identifiable {
        let title: String
        let value: String
        let tone: BadgeTone

        var id: String { title }
    }

    enum BadgeTone {
        case neutral
        case active
        case success
    }

    enum ConnectionMode: String, CaseIterable, Identifiable {
        case gameCenter = "Game Center"
        case bluetooth = "Bluetooth"

        var id: String { rawValue }
    }

    @Published var sessionCode = ""
    @Published var pendingCode = ""
    @Published var isPresentingMatchmaker = false
    @Published var gameState = GameState()
    @Published var message = "Create a session and invite another player."
    @Published var connectionMode: ConnectionMode = .gameCenter
    @Published var toastMessage: String?
    @Published var hapticSignal = 0

    let gameKitService = GameKitService()
    let bluetoothService = BluetoothSessionService()

    private var cancellables: Set<AnyCancellable> = []
    private var localMark: PlayerMark?
    private var toastDismissTask: Task<Void, Never>?

    init() {
        NotificationCenter.default.publisher(for: .didReceiveMatchData)
            .receive(on: RunLoop.main)
            .sink { [weak self] notification in
                guard
                    let self,
                    let envelope = notification.object as? MatchDataEnvelope
                else { return }
                self.handleIncomingData(envelope.data, from: envelope.senderID)
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: .didReceiveBluetoothData)
            .receive(on: RunLoop.main)
            .sink { [weak self] notification in
                guard
                    let self,
                    let envelope = notification.object as? MatchDataEnvelope
                else { return }
                self.handleIncomingData(envelope.data, from: envelope.senderID)
            }
            .store(in: &cancellables)

        gameKitService.$connectionMessage
            .sink { [weak self] status in
                guard let self, self.connectionMode == .gameCenter else { return }
                self.message = status
            }
            .store(in: &cancellables)

        gameKitService.$playerIDs
            .sink { [weak self] _ in
                guard let self else { return }
                guard self.connectionMode == .gameCenter else { return }
                self.assignLocalMarkIfPossible()
                self.updateTurnMessage()
                if self.gameKitService.allPlayersConnected, self.localMark == .x {
                    self.publishCurrentState()
                }
                self.announceRoundStarterIfNeeded()
            }
            .store(in: &cancellables)

        bluetoothService.$connectionMessage
            .sink { [weak self] status in
                guard let self, self.connectionMode == .bluetooth else { return }
                self.message = status
            }
            .store(in: &cancellables)

        bluetoothService.$connectedPeerIDs
            .sink { [weak self] _ in
                guard let self else { return }
                guard self.connectionMode == .bluetooth else { return }
                self.assignLocalMarkIfPossible()
                self.updateTurnMessage()
                if self.bluetoothService.allPlayersConnected, self.localMark == .x {
                    self.publishCurrentState()
                }
                self.announceRoundStarterIfNeeded()
            }
            .store(in: &cancellables)
    }

    func authenticate() {
        if connectionMode == .gameCenter {
            gameKitService.authenticatePlayer()
        }
    }

    func setConnectionMode(_ mode: ConnectionMode) {
        guard mode != connectionMode else { return }
        leaveSession()
        connectionMode = mode
        if mode == .gameCenter {
            authenticate()
        } else {
            message = "Bluetooth mode selected."
        }
    }

    func createSession() {
        let code = String(Int.random(in: 1000...9999))
        pendingCode = code
        sessionCode = code
        if connectionMode == .gameCenter {
            isPresentingMatchmaker = true
        } else {
            bluetoothService.hostSession(code: code)
        }
    }

    func joinSession() {
        guard sessionCode.count == 4, Int(sessionCode) != nil else {
            message = "Enter a valid 4-digit code."
            return
        }
        pendingCode = sessionCode
        if connectionMode == .gameCenter {
            isPresentingMatchmaker = true
        } else {
            bluetoothService.joinSession(code: sessionCode)
        }
    }

    func playerGroupForMatch() -> Int {
        Int(pendingCode) ?? 0
    }

    func didAttach(match: GKMatch) {
        gameKitService.attachMatch(match)
        assignLocalMarkIfPossible()
        resetGame(sendToPeers: false)
    }

    func leaveSession() {
        gameKitService.leaveMatch()
        bluetoothService.leaveSession()
        localMark = nil
        resetGame(sendToPeers: false)
    }

    func selectCell(at index: Int) {
        guard let localMark else { return }
        guard allPlayersConnected else {
            message = "Waiting for opponent to connect."
            return
        }

        let previousOutcome = gameState.outcome
        let changed = gameState.applyMove(at: index, by: localMark)
        if changed {
            publishCurrentState()
            updateTurnMessage()
            triggerOutcomeEffects(from: previousOutcome, to: gameState.outcome)
        }
    }

    func resetGame(sendToPeers: Bool = true) {
        gameState.reset()
        updateTurnMessage()
        announceRoundStarterIfNeeded()
        if sendToPeers {
            let payload = MatchPayload(kind: .reset, state: gameState)
            if connectionMode == .gameCenter {
                gameKitService.send(payload)
            } else {
                bluetoothService.send(payload)
            }
        }
    }

    func isLocalPlayersTurn() -> Bool {
        guard let localMark else { return false }
        return gameState.outcome == .playing && localMark == gameState.currentTurn
    }

    func markForCell(_ index: Int) -> String {
        guard (0..<gameState.board.count).contains(index), let mark = gameState.board[index] else {
            return ""
        }
        return mark.displayTitle
    }

    func localMarkTitle() -> String {
        localMark?.displayTitle ?? "-"
    }

    func currentTransportTitle() -> String {
        connectionMode.rawValue
    }

    func isWinningCell(_ index: Int) -> Bool {
        gameState.winningLine?.contains(index) == true
    }

    func bluetoothNearbyPeers() -> [String] {
        bluetoothService.discoveredPeerIDs.sorted()
    }

    func bluetoothStatusBadges() -> [StatusBadge] {
        let roleValue: String = switch bluetoothService.presenceState {
        case .idle: "Idle"
        case .hosting: "Host"
        case .browsing: "Join"
        }

        let discoveryValue: String = switch bluetoothService.presenceState {
        case .idle: "Stopped"
        case .hosting: "Advertising"
        case .browsing: "Scanning"
        }

        let linkValue: String = switch bluetoothService.peerConnectionState {
        case .connected: "Connected"
        case .connecting: "Connecting"
        case .notConnected: "Waiting"
        @unknown default: "Unknown"
        }

        return [
            StatusBadge(title: "Role", value: roleValue, tone: roleValue == "Idle" ? .neutral : .active),
            StatusBadge(title: "Discovery", value: discoveryValue, tone: discoveryValue == "Stopped" ? .neutral : .active),
            StatusBadge(title: "Link", value: linkValue, tone: linkValue == "Connected" ? .success : .active)
        ]
    }

    private func publishCurrentState() {
        if connectionMode == .gameCenter {
            gameKitService.send(MatchPayload(kind: .state, state: gameState))
        } else {
            bluetoothService.send(MatchPayload(kind: .state, state: gameState))
        }
    }

    private func assignLocalMarkIfPossible() {
        if connectionMode == .gameCenter {
            guard gameKitService.playerIDs.count == 2 else {
                localMark = nil
                return
            }
            let sorted = gameKitService.playerIDs.sorted()
            localMark = sorted.first == gameKitService.localPlayerID ? .x : .o
        } else {
            guard bluetoothService.allPlayersConnected else {
                localMark = nil
                return
            }
            // Deterministic Bluetooth role assignment: host starts as X, joiner as O.
            localMark = bluetoothService.presenceState == .hosting ? .x : .o
        }
    }

    private func updateTurnMessage() {
        switch gameState.outcome {
        case .playing:
            let isMine = isLocalPlayersTurn()
            message = isMine ? "Your turn (\(localMarkTitle()))." : "Opponent's turn."
        case .draw:
            message = "Draw game. Tap New Round."
        case .win(let player):
            if player == localMark {
                message = "You won this round."
            } else {
                message = "Opponent won this round."
            }
        }
    }

    private func handleIncomingData(_ data: Data, from senderID: String) {
        if connectionMode == .gameCenter, senderID == gameKitService.localPlayerID { return }
        if connectionMode == .bluetooth, senderID == bluetoothService.localPeerToken { return }
        guard let payload = try? JSONDecoder().decode(MatchPayload.self, from: data) else { return }
        let previousOutcome = gameState.outcome

        switch payload.kind {
        case .state:
            if let state = payload.state {
                gameState = state
                updateTurnMessage()
                triggerOutcomeEffects(from: previousOutcome, to: gameState.outcome)
            }
        case .reset:
            gameState.reset()
            updateTurnMessage()
            announceRoundStarterIfNeeded()
        }
    }

    private var allPlayersConnected: Bool {
        connectionMode == .gameCenter
            ? gameKitService.allPlayersConnected
            : bluetoothService.allPlayersConnected
    }

    private func triggerOutcomeEffects(from previous: GameOutcome, to current: GameOutcome) {
        if case .win = current, previous != current {
            hapticSignal += 1
        }
    }

    private func announceRoundStarterIfNeeded() {
        guard allPlayersConnected else { return }
        guard gameState.outcome == .playing else { return }
        guard gameState.board.allSatisfy({ $0 == nil }) else { return }
        guard let localMark else { return }

        if localMark == .x {
            showToast("You start this round.")
        } else {
            showToast("Opponent starts this round.")
        }
    }

    private func showToast(_ text: String) {
        toastDismissTask?.cancel()
        toastMessage = text
        toastDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            self?.toastMessage = nil
        }
    }
}
