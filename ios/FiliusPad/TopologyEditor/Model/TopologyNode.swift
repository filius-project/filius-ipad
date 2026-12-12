import CoreGraphics
import Foundation

enum TopologyNodeKind: String, CaseIterable {
    case pc
    case notebook
    case networkSwitch
    case router
    case gateway
    case remoteLink
    case unsupported

    var isPCClassEndpoint: Bool {
        self == .pc || self == .notebook
    }
}


enum TopologyHostLabelPolicy: String, Codable, CaseIterable, Equatable {
    case manual
    case ipAddress
    case macAddress
    case ipAndMAC
}

struct TopologyPortMetadata: Identifiable, Equatable {
    let id: UUID
    var label: String
    var isOccupied: Bool
    private(set) var importedMACAddress: String?

    init(
        id: UUID = UUID(),
        label: String,
        isOccupied: Bool = false,
        importedMACAddress: String? = nil
    ) {
        self.id = id
        self.label = label
        self.isOccupied = isOccupied
        self.importedMACAddress = Self.canonicalMACAddress(importedMACAddress)
    }

    var effectiveMACAddress: String {
        importedMACAddress ?? Self.stableGeneratedMACAddress(for: id)
    }

    static func stableGeneratedMACAddress(for portID: UUID) -> String {
        let compact = portID.uuidString.replacingOccurrences(of: "-", with: "")
        let suffix = Array(compact.suffix(10))
        var octets = ["02"]
        for offset in stride(from: 0, to: suffix.count, by: 2) {
            octets.append(String(suffix[offset...min(offset + 1, suffix.count - 1)]).uppercased())
        }
        return octets.joined(separator: ":")
    }

    static func canonicalMACAddress(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        let segments = value.split(separator: ":", omittingEmptySubsequences: false)
        guard segments.count == 6,
              segments.allSatisfy({ segment in
                  segment.count == 2 && segment.allSatisfy(\.isHexDigit)
              }) else { return nil }
        return segments.map { $0.uppercased() }.joined(separator: ":")
    }
}

struct TopologyNode: Identifiable, Equatable {
    let id: UUID
    var kind: TopologyNodeKind
    var displayName: String
    var hostLabelPolicy: TopologyHostLabelPolicy
    var position: CGPoint
    var ports: [TopologyPortMetadata]

    init(
        id: UUID,
        kind: TopologyNodeKind,
        displayName: String? = nil,
        hostLabelPolicy: TopologyHostLabelPolicy = .manual,
        position: CGPoint,
        ports: [TopologyPortMetadata]? = nil
    ) {
        self.id = id
        self.kind = kind
        let normalizedDisplayName = displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.displayName = normalizedDisplayName.flatMap { $0.isEmpty ? nil : $0 }
            ?? TopologyNode.defaultDisplayName(for: kind)
        self.hostLabelPolicy = kind.isPCClassEndpoint ? hostLabelPolicy : .manual
        self.position = position
        self.ports = ports ?? TopologyNode.defaultPorts(for: kind)
    }

    static func defaultDisplayName(for kind: TopologyNodeKind) -> String {
        // Like Java Filius, new devices are named in the app's language
        // (German: Rechner, Vermittlungsrechner, ...).
        switch kind {
        case .pc: FiliusLocalization.t("palette.pc")
        case .notebook: FiliusLocalization.t("model.notebook")
        case .networkSwitch: FiliusLocalization.t("model.switch")
        case .router: FiliusLocalization.t("model.router")
        case .gateway: FiliusLocalization.t("model.gateway")
        case .remoteLink: FiliusLocalization.t("model.remoteLink")
        case .unsupported: FiliusLocalization.t("model.unsupported")
        }
    }

    static func defaultPorts(for kind: TopologyNodeKind) -> [TopologyPortMetadata] {
        switch kind {
        case .pc, .notebook:
            return [TopologyPortMetadata(label: "eth0")]
        case .networkSwitch:
            // Java Switch constructs exactly 24 physical ports.
            return (1...24).map { index in
                TopologyPortMetadata(label: "sw\(index)")
            }
        case .router:
            // Java Vermittlungsrechner starts with one configurable network interface.
            return [TopologyPortMetadata(label: "rt1")]
        case .gateway:
            // Java Gateway has fixed WAN (index 0) and LAN (index 1) interfaces.
            return [
                TopologyPortMetadata(label: "wan0"),
                TopologyPortMetadata(label: "lan0")
            ]
        case .remoteLink:
            // The native Remote Link exposes one local physical attachment, matching Java Modem.
            return [TopologyPortMetadata(label: "remote0")]
        case .unsupported:
            return []
        }
    }
}
