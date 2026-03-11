//
//  GameView.swift
//  Tiktak-game
//

import SwiftUI
import GameKit
import UIKit

struct GameView: View {
    @StateObject private var viewModel = GameViewModel()

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color.indigo.opacity(0.9), Color.black],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 18) {
                    headerCard
                    sessionCard
                    boardCard
                }
                .padding()
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            UIApplication.shared.endEditing()
        }
        .onAppear {
            viewModel.authenticate()
        }
        .onChange(of: viewModel.hapticSignal) { _ in
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        .sheet(isPresented: $viewModel.isPresentingMatchmaker) {
            MatchmakerSheet(
                request: viewModel.gameKitService.makeMatchRequest(playerGroup: viewModel.playerGroupForMatch()),
                onCancel: {
                    viewModel.isPresentingMatchmaker = false
                },
                onMatchFound: { match in
                    viewModel.isPresentingMatchmaker = false
                    viewModel.didAttach(match: match)
                }
            )
        }
        .sheet(item: Binding(
            get: {
                viewModel.gameKitService.authViewController.map(AuthWrapper.init(viewController:))
            },
            set: { _ in
                viewModel.gameKitService.authViewController = nil
            }
        )) { wrapped in
            GameCenterAuthSheet(viewController: wrapped.viewController)
        }
        .overlay(alignment: .top) {
            if let toast = viewModel.toastMessage {
                Text(toast)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(.black.opacity(0.7))
                    .clipShape(Capsule())
                    .padding(.top, 10)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: viewModel.toastMessage)
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Tic-Tac-Toe")
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text("Modern multiplayer with Game Center & Bluetooth")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.8))
            Text(viewModel.message)
                .font(.footnote)
                .foregroundStyle(.mint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var sessionCard: some View {
        VStack(spacing: 12) {
            Picker("Connection", selection: $viewModel.connectionMode) {
                ForEach(GameViewModel.ConnectionMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: viewModel.connectionMode) { selected in
                viewModel.setConnectionMode(selected)
            }

            HStack {
                playerChip(title: "You", value: viewModel.localMarkTitle())
                Spacer()
                playerChip(title: "Session", value: viewModel.pendingCode.isEmpty ? "-" : viewModel.pendingCode)
                Spacer()
                playerChip(title: "Mode", value: viewModel.currentTransportTitle())
            }

            HStack(spacing: 12) {
                Button("Create Session") {
                    viewModel.createSession()
                }
                .buttonStyle(PrimaryGlassButton())

                Button("Leave") {
                    viewModel.leaveSession()
                }
                .buttonStyle(SecondaryGlassButton())
            }

            HStack(spacing: 10) {
                TextField("Join code", text: $viewModel.sessionCode)
                    .keyboardType(.numberPad)
                    .textInputAutocapitalization(.never)
                    .padding(.horizontal, 12)
                    .frame(height: 44)
                    .background(.white.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                Button("Join") {
                    viewModel.joinSession()
                }
                .buttonStyle(PrimaryGlassButton())
            }

            if viewModel.connectionMode == .bluetooth {
                Text("Bluetooth mode uses nearby discovery (Bluetooth/Wi-Fi).")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 8) {
                    ForEach(viewModel.bluetoothStatusBadges()) { badge in
                        VStack(spacing: 2) {
                            Text(badge.title.uppercased())
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.65))
                            Text(badge.value)
                                .font(.caption.weight(.semibold))
                        }
                        .padding(.vertical, 8)
                        .padding(.horizontal, 10)
                        .frame(maxWidth: .infinity)
                        .background(badgeColor(for: badge.tone))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Nearby Peers")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))

                    if viewModel.bluetoothNearbyPeers().isEmpty {
                        Text("No nearby peers discovered yet.")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.6))
                    } else {
                        ForEach(viewModel.bluetoothNearbyPeers(), id: \.self) { peer in
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(.mint)
                                    .frame(width: 6, height: 6)
                                Text(peer)
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.92))
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(.white.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .foregroundStyle(.white)
        .padding(20)
        .background(.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var boardCard: some View {
        VStack(spacing: 14) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(0..<9, id: \.self) { index in
                    Button {
                        viewModel.selectCell(at: index)
                    } label: {
                        Text(viewModel.markForCell(index))
                            .font(.system(size: 38, weight: .bold, design: .rounded))
                            .frame(maxWidth: .infinity, minHeight: 90)
                            .background(cellBackgroundColor(index))
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(!viewModel.isLocalPlayersTurn())
                }
            }

            Button("New Round") {
                viewModel.resetGame()
            }
            .buttonStyle(SecondaryGlassButton())
        }
        .foregroundStyle(.white)
        .padding(20)
        .background(.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func playerChip(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased())
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.6))
            Text(value)
                .font(.headline)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func badgeColor(for tone: GameViewModel.BadgeTone) -> Color {
        switch tone {
        case .neutral:
            return .white.opacity(0.14)
        case .active:
            return .indigo.opacity(0.45)
        case .success:
            return .mint.opacity(0.45)
        }
    }

    private func cellBackgroundColor(_ index: Int) -> Color {
        if viewModel.isWinningCell(index) {
            return .green.opacity(0.55)
        }
        return .white.opacity(0.12)
    }
}

private struct AuthWrapper: Identifiable {
    let id = UUID()
    let viewController: UIViewController
}

private struct PrimaryGlassButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(height: 44)
            .background(.mint.opacity(configuration.isPressed ? 0.6 : 0.9))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct SecondaryGlassButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(height: 44)
            .background(.white.opacity(configuration.isPressed ? 0.12 : 0.2))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

#Preview {
    GameView()
}

private extension UIApplication {
    func endEditing() {
        sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}
