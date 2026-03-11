//
//  TicTacToeModels.swift
//  Tiktak-game
//

import Foundation

enum PlayerMark: String, Codable, CaseIterable {
    case x
    case o

    var displayTitle: String {
        rawValue.uppercased()
    }

    var next: PlayerMark {
        self == .x ? .o : .x
    }
}

enum GameOutcome: Codable, Equatable {
    case playing
    case draw
    case win(PlayerMark)

    var title: String {
        switch self {
        case .playing:
            return "In Progress"
        case .draw:
            return "Draw"
        case .win(let player):
            return "\(player.displayTitle) Wins"
        }
    }
}

struct GameState: Codable, Equatable {
    var board: [PlayerMark?]
    var currentTurn: PlayerMark
    var outcome: GameOutcome
    var winningLine: [Int]?

    init() {
        board = Array(repeating: nil, count: 9)
        currentTurn = .x
        outcome = .playing
        winningLine = nil
    }

    mutating func reset() {
        self = GameState()
    }

    mutating func applyMove(at index: Int, by player: PlayerMark) -> Bool {
        guard (0..<9).contains(index) else { return false }
        guard outcome == .playing else { return false }
        guard board[index] == nil else { return false }
        guard player == currentTurn else { return false }

        board[index] = player

        if let winningPattern = findWinningPattern(for: player) {
            outcome = .win(player)
            winningLine = winningPattern
            return true
        }

        if board.allSatisfy({ $0 != nil }) {
            outcome = .draw
            return true
        }

        currentTurn = currentTurn.next
        return true
    }

    private func findWinningPattern(for player: PlayerMark) -> [Int]? {
        let winningPatterns: [[Int]] = [
            [0, 1, 2], [3, 4, 5], [6, 7, 8],
            [0, 3, 6], [1, 4, 7], [2, 5, 8],
            [0, 4, 8], [2, 4, 6]
        ]

        return winningPatterns.first { pattern in
            pattern.allSatisfy { board[$0] == player }
        }
    }
}

struct MatchPayload: Codable {
    enum Kind: String, Codable {
        case state
        case reset
    }

    let kind: Kind
    let state: GameState?
}
