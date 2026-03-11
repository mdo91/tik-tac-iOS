//
//  GameStateTests.swift
//  Tiktak-gameTests
//

import Testing
@testable import Tiktak_game

struct GameStateTests {
    @Test
    func detectsWinCorrectly() {
        var game = GameState()

        #expect(game.applyMove(at: 0, by: .x))
        #expect(game.applyMove(at: 3, by: .o))
        #expect(game.applyMove(at: 1, by: .x))
        #expect(game.applyMove(at: 4, by: .o))
        #expect(game.applyMove(at: 2, by: .x))

        #expect(game.outcome == .win(.x))
    }

    @Test
    func rejectsOutOfTurnMove() {
        var game = GameState()
        #expect(game.applyMove(at: 0, by: .o) == false)
        #expect(game.board[0] == nil)
    }
}
