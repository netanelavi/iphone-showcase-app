import MultipeerConnectivity
import NearbyInteraction
import SwiftUI

/// Two iPhones with this app find each other over Multipeer, swap UWB tokens, then measure distance.
final class UWBModel: NSObject, ObservableObject, NISessionDelegate, MCSessionDelegate,
                      MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    @Published var status = "מחפש אייפון קרוב עם האפליקציה"
    @Published var distance: Float?
    @Published var direction: SIMD3<Float>?

    private let peerID = MCPeerID(displayName: UIDevice.current.name + "-" + UUID().uuidString.prefix(4))
    private lazy var mcSession = MCSession(peer: peerID, securityIdentity: nil, encryptionPreference: .required)
    private lazy var advertiser = MCNearbyServiceAdvertiser(peer: peerID, discoveryInfo: nil, serviceType: "showcase-uwb")
    private lazy var browser = MCNearbyServiceBrowser(peer: peerID, serviceType: "showcase-uwb")
    private var niSession: NISession?

    func start() {
        guard NISession.deviceCapabilities.supportsPreciseDistanceMeasurement else {
            status = "המכשיר לא תומך ב-UWB"
            return
        }
        mcSession.delegate = self
        advertiser.delegate = self
        browser.delegate = self
        advertiser.startAdvertisingPeer()
        browser.startBrowsingForPeers()
    }

    func stop() {
        advertiser.stopAdvertisingPeer()
        browser.stopBrowsingForPeers()
        mcSession.disconnect()
        niSession?.invalidate()
        niSession = nil
    }

    // MARK: Discovery

    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        // Only one side invites, so the two devices do not collide.
        if self.peerID.displayName < peerID.displayName {
            browser.invitePeer(peerID, to: mcSession, withContext: nil, timeout: 15)
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                    withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        invitationHandler(true, mcSession)
    }

    // MARK: Token exchange

    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async {
            switch state {
            case .connected:
                self.status = "מחובר, מחליף נתונים"
                self.sendToken(to: peerID)
            case .connecting: self.status = "מתחבר..."
            case .notConnected: self.status = "מחפש אייפון קרוב עם האפליקציה"
            @unknown default: break
            }
        }
    }

    private func sendToken(to peer: MCPeerID) {
        let nearby = NISession()
        nearby.delegate = self
        niSession = nearby
        guard let token = nearby.discoveryToken,
              let data = try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true) else { return }
        try? mcSession.send(data, toPeers: [peer], with: .reliable)
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard let token = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NIDiscoveryToken.self, from: data) else { return }
        DispatchQueue.main.async {
            self.niSession?.run(NINearbyPeerConfiguration(peerToken: token))
            self.status = "מודד"
        }
    }

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}

    // MARK: Ranging

    func session(_ session: NISession, didUpdate nearbyObjects: [NINearbyObject]) {
        guard let object = nearbyObjects.first else { return }
        DispatchQueue.main.async {
            self.distance = object.distance
            self.direction = object.direction
        }
    }

    func session(_ session: NISession, didInvalidateWith error: Error) {
        DispatchQueue.main.async { self.status = "המדידה נעצרה" }
    }
}

struct UWBView: View {
    @StateObject private var model = UWBModel()

    var body: some View {
        VStack(spacing: 16) {
            Text(model.distance.map { String(format: "%.2f מ׳", $0) } ?? "—")
                .font(.system(size: 64, weight: .bold).monospacedDigit())
            if let d = model.direction {
                Text("\(d.x > 0.1 ? "ימינה" : d.x < -0.1 ? "שמאלה" : "ישר"), \(d.y > 0.1 ? "למעלה" : d.y < -0.1 ? "למטה" : "בגובה שלך")")
                    .font(.title3)
            }
            Text(model.status).foregroundStyle(.secondary)
            Text("פתח את המסך הזה בשני אייפונים קרובים").font(.footnote).foregroundStyle(.secondary)
        }
        .navigationTitle("UWB")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: model.start)
        .onDisappear(perform: model.stop)
    }
}
