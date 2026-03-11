//
//  BluetoothSessionService.swift
//  Tiktak-game
//

import Foundation
import Combine
import MultipeerConnectivity
import UIKit

@MainActor
final class BluetoothSessionService: NSObject, ObservableObject {
    enum PresenceState {
        case idle
        case hosting
        case browsing
    }

    @Published var connectionMessage = "Bluetooth idle."
    @Published var connectedPeerIDs: [String] = []
    @Published var discoveredPeerIDs: [String] = []
    @Published var presenceState: PresenceState = .idle
    @Published var peerConnectionState: MCSessionState = .notConnected

    private(set) var localPeerID: MCPeerID
    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var currentCode = ""
    private var invitedPeerIDs: Set<String> = []
    private var reconnectWorkItem: DispatchWorkItem?

    private let serviceType = "tiktakmatch"

    override init() {
        let deviceName = UIDevice.current.name
        localPeerID = MCPeerID(displayName: String(deviceName.prefix(24)))
        super.init()
    }

    var allPlayersConnected: Bool {
        (session?.connectedPeers.count ?? 0) >= 1
    }

    var localPeerToken: String {
        peerToken(for: localPeerID)
    }

    func hostSession(code: String) {
        cleanupNetworking()
        currentCode = code
        presenceState = .hosting

        let session = MCSession(peer: localPeerID, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        self.session = session

        let advertiser = MCNearbyServiceAdvertiser(
            peer: localPeerID,
            discoveryInfo: ["code": code],
            serviceType: serviceType
        )
        advertiser.delegate = self
        advertiser.startAdvertisingPeer()
        self.advertiser = advertiser

        connectionMessage = "Hosting Bluetooth session \(code). Waiting for opponent..."
        updateConnectedPeers()
    }

    func joinSession(code: String) {
        cleanupNetworking()
        currentCode = code
        presenceState = .browsing

        let session = MCSession(peer: localPeerID, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        self.session = session

        let browser = MCNearbyServiceBrowser(peer: localPeerID, serviceType: serviceType)
        browser.delegate = self
        self.browser = browser
        startBrowsing()

        connectionMessage = "Searching nearby sessions for code \(code)..."
        updateConnectedPeers()
    }

    func send(_ payload: MatchPayload) {
        guard
            let session,
            !session.connectedPeers.isEmpty
        else { return }

        do {
            let encoded = try JSONEncoder().encode(payload)
            try session.send(encoded, toPeers: session.connectedPeers, with: .reliable)
        } catch {
            connectionMessage = "Bluetooth send failed: \(error.localizedDescription)"
        }
    }

    func leaveSession() {
        cleanupNetworking()
        connectionMessage = "Bluetooth session ended."
        updateConnectedPeers()
    }

    private func cleanupNetworking() {
        reconnectWorkItem?.cancel()
        reconnectWorkItem = nil
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        session?.disconnect()
        session?.delegate = nil
        advertiser?.delegate = nil
        browser?.delegate = nil
        advertiser = nil
        browser = nil
        session = nil
        currentCode = ""
        invitedPeerIDs = []
        discoveredPeerIDs = []
        presenceState = .idle
        peerConnectionState = .notConnected
    }

    private func startBrowsing() {
        guard presenceState == .browsing else { return }
        browser?.stopBrowsingForPeers()
        browser?.startBrowsingForPeers()
    }

    private func scheduleReconnectScan() {
        reconnectWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            guard self.presenceState == .browsing else { return }
            guard self.peerConnectionState != .connected else { return }
            self.connectionMessage = "Re-scanning for session \(self.currentCode)..."
            self.startBrowsing()
        }
        reconnectWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    private func updateConnectedPeers() {
        guard let session else {
            connectedPeerIDs = [localPeerToken]
            return
        }
        var peers = session.connectedPeers.map(peerToken(for:))
        peers.append(localPeerToken)
        connectedPeerIDs = Array(Set(peers)).sorted()
    }

    private func peerToken(for peer: MCPeerID) -> String {
        "\(peer.displayName)#\(peer.hashValue)"
    }
}

extension BluetoothSessionService: MCSessionDelegate {
    nonisolated func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        Task { @MainActor in
            updateConnectedPeers()
            peerConnectionState = state
            switch state {
            case .connected:
                connectionMessage = "Bluetooth opponent connected."
                browser?.stopBrowsingForPeers()
                discoveredPeerIDs.removeAll(where: { $0 == peerID.displayName })
                reconnectWorkItem?.cancel()
            case .connecting:
                connectionMessage = "Bluetooth connecting..."
            case .notConnected:
                invitedPeerIDs.remove(peerID.displayName)
                connectionMessage = presenceState == .browsing
                    ? "Peer disconnected. Reconnecting..."
                    : "Bluetooth peer disconnected."
                if presenceState == .browsing {
                    scheduleReconnectScan()
                }
            @unknown default:
                connectionMessage = "Bluetooth state changed."
            }
        }
    }

    nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        Task { @MainActor in
            NotificationCenter.default.post(
                name: .didReceiveBluetoothData,
                object: MatchDataEnvelope(data: data, senderID: peerToken(for: peerID))
            )
        }
    }

    nonisolated func session(
        _ session: MCSession,
        didReceive stream: InputStream,
        withName streamName: String,
        fromPeer peerID: MCPeerID
    ) {}

    nonisolated func session(
        _ session: MCSession,
        didStartReceivingResourceWithName resourceName: String,
        fromPeer peerID: MCPeerID,
        with progress: Progress
    ) {}

    nonisolated func session(
        _ session: MCSession,
        didFinishReceivingResourceWithName resourceName: String,
        fromPeer peerID: MCPeerID,
        at localURL: URL?,
        withError error: Error?
    ) {}
}

extension BluetoothSessionService: MCNearbyServiceAdvertiserDelegate {
    nonisolated func advertiser(
        _ advertiser: MCNearbyServiceAdvertiser,
        didReceiveInvitationFromPeer peerID: MCPeerID,
        withContext context: Data?,
        invitationHandler: @escaping (Bool, MCSession?) -> Void
    ) {
        Task { @MainActor in
            invitationHandler(true, session)
        }
    }
}

extension BluetoothSessionService: MCNearbyServiceBrowserDelegate {
    nonisolated func browser(
        _ browser: MCNearbyServiceBrowser,
        foundPeer peerID: MCPeerID,
        withDiscoveryInfo info: [String : String]?
    ) {
        Task { @MainActor in
            guard let code = info?["code"], code == currentCode, let session else { return }
            guard session.connectedPeers.isEmpty else { return }
            guard peerConnectionState != .connecting else { return }
            if !discoveredPeerIDs.contains(peerID.displayName) {
                discoveredPeerIDs.append(peerID.displayName)
            }
            guard !invitedPeerIDs.contains(peerID.displayName) else { return }
            invitedPeerIDs.insert(peerID.displayName)
            browser.invitePeer(peerID, to: session, withContext: nil, timeout: 30)
            connectionMessage = "Request sent to \(peerID.displayName)..."
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        Task { @MainActor in
            discoveredPeerIDs.removeAll(where: { $0 == peerID.displayName })
            invitedPeerIDs.remove(peerID.displayName)
        }
    }
}

extension Notification.Name {
    static let didReceiveBluetoothData = Notification.Name("didReceiveBluetoothData")
}
