import Combine
import Foundation

// MARK: - Connection filter for the packet view

enum TopologyPacketConnectionProtocol: String, Equatable, CaseIterable {
    case tcp
    case udp
    case icmp

    init?(ipv4ProtocolNumber: String) {
        switch ipv4ProtocolNumber {
        case "1": self = .icmp
        case "6": self = .tcp
        case "17": self = .udp
        default: return nil
        }
    }
}

struct TopologyPacketConnectionEndpoint: Equatable {
    let ipAddress: String
    let port: UInt16?
}

/// A query typed into the packet view filter field.
///
/// Plain text searches source, destination, protocol, layer and details.
/// `a.b.c.d <-> e.f.g.h` matches both directions between two IPv4 addresses,
/// optionally preceded by `tcp`, `udp` or `icmp` and with optional ports (`ip:port`).
enum TopologyPacketConnectionQuery: Equatable {
    case none
    case text(String)
    case connection(
        protocolFilter: TopologyPacketConnectionProtocol?,
        first: TopologyPacketConnectionEndpoint,
        second: TopologyPacketConnectionEndpoint
    )
    case invalid

    static let connectionSeparator = "<->"

    static func parse(_ rawValue: String) -> TopologyPacketConnectionQuery {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .none }
        guard trimmed.contains(connectionSeparator) else { return .text(trimmed.lowercased()) }

        let sides = trimmed.components(separatedBy: connectionSeparator)
        guard sides.count == 2 else { return .invalid }

        let leftTokens = sides[0].split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        let rightTokens = sides[1].split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        guard rightTokens.count == 1, leftTokens.count == 1 || leftTokens.count == 2 else { return .invalid }

        var protocolFilter: TopologyPacketConnectionProtocol?
        if leftTokens.count == 2 {
            guard let parsedProtocol = TopologyPacketConnectionProtocol(rawValue: leftTokens[0].lowercased()) else {
                return .invalid
            }
            protocolFilter = parsedProtocol
        }

        guard let first = parseEndpoint(leftTokens[leftTokens.count - 1]),
              let second = parseEndpoint(rightTokens[0])
        else { return .invalid }

        if protocolFilter == .icmp, first.port != nil || second.port != nil {
            return .invalid
        }
        return .connection(protocolFilter: protocolFilter, first: first, second: second)
    }

    static func parseEndpoint(_ token: String) -> TopologyPacketConnectionEndpoint? {
        let parts = token.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 1 || parts.count == 2 else { return nil }
        guard isIPv4Address(parts[0]) else { return nil }
        if parts.count == 2 {
            guard let port = UInt16(parts[1]) else { return nil }
            return TopologyPacketConnectionEndpoint(ipAddress: parts[0], port: port)
        }
        return TopologyPacketConnectionEndpoint(ipAddress: parts[0], port: nil)
    }

    static func isIPv4Address(_ value: String) -> Bool {
        let octets = value.split(separator: ".", omittingEmptySubsequences: false)
        guard octets.count == 4 else { return false }
        return octets.allSatisfy { octet in
            guard !octet.isEmpty, octet.count <= 3, octet.allSatisfy(\.isNumber), let number = Int(octet) else {
                return false
            }
            return number >= 0 && number <= 255
        }
    }

    var isActive: Bool {
        switch self {
        case .none: return false
        case .text, .connection, .invalid: return true
        }
    }

    var isInvalid: Bool {
        self == .invalid
    }
}

/// IP addresses, protocol and ports of one IPv4 packet, collected from all trace rows that carry it.
struct TopologyPacketConnectionSummary: Equatable {
    var protocolKind: TopologyPacketConnectionProtocol?
    var senderIPAddress: String?
    var receiverIPAddress: String?
    var sourcePort: UInt16?
    var destinationPort: UInt16?

    var sender: TopologyPacketConnectionEndpoint? {
        senderIPAddress.map { TopologyPacketConnectionEndpoint(ipAddress: $0, port: sourcePort) }
    }

    var receiver: TopologyPacketConnectionEndpoint? {
        receiverIPAddress.map { TopologyPacketConnectionEndpoint(ipAddress: $0, port: destinationPort) }
    }
}

enum TopologyPacketConnectionFilter {
    /// Builds one summary per packet identity from the header fields of all given rows.
    static func summaries(for rows: [TopologyPacketMessageRow]) -> [UInt64: TopologyPacketConnectionSummary] {
        var summaries: [UInt64: TopologyPacketConnectionSummary] = [:]
        for row in rows {
            guard let packetIdentity = row.trace.packetIdentity else { continue }
            var summary = summaries[packetIdentity] ?? TopologyPacketConnectionSummary()
            for field in row.trace.beforeHeaders + row.trace.afterHeaders {
                switch field.name {
                case "senderIP":
                    // ARP also uses senderIP/targetIP, but ARP traces carry no packet identity.
                    if summary.senderIPAddress == nil { summary.senderIPAddress = field.value }
                case "receiverIP":
                    if summary.receiverIPAddress == nil { summary.receiverIPAddress = field.value }
                case "protocol":
                    if summary.protocolKind == nil {
                        summary.protocolKind = TopologyPacketConnectionProtocol(ipv4ProtocolNumber: field.value)
                    }
                case "sourcePort":
                    if summary.sourcePort == nil { summary.sourcePort = UInt16(field.value) }
                case "destinationPort":
                    if summary.destinationPort == nil { summary.destinationPort = UInt16(field.value) }
                default:
                    break
                }
            }
            summaries[packetIdentity] = summary
        }
        return summaries
    }

    static func filter(
        _ rows: [TopologyPacketMessageRow],
        query: TopologyPacketConnectionQuery,
        summaries: [UInt64: TopologyPacketConnectionSummary]
    ) -> [TopologyPacketMessageRow] {
        switch query {
        case .none:
            return rows
        case .invalid:
            return []
        case .text, .connection:
            return rows.filter { matches($0, query: query, summaries: summaries) }
        }
    }

    static func matches(
        _ row: TopologyPacketMessageRow,
        query: TopologyPacketConnectionQuery,
        summaries: [UInt64: TopologyPacketConnectionSummary]
    ) -> Bool {
        switch query {
        case .none:
            return true
        case .invalid:
            return false
        case let .text(needle):
            return [row.source, row.destination, row.protocolName, row.layerName, row.detail]
                .contains { $0.lowercased().contains(needle) }
        case let .connection(protocolFilter, first, second):
            guard let packetIdentity = row.trace.packetIdentity,
                  let summary = summaries[packetIdentity],
                  let sender = summary.sender,
                  let receiver = summary.receiver
            else { return false }
            if let protocolFilter, summary.protocolKind != protocolFilter { return false }
            return (endpoint(sender, matches: first) && endpoint(receiver, matches: second))
                || (endpoint(sender, matches: second) && endpoint(receiver, matches: first))
        }
    }

    private static func endpoint(
        _ actual: TopologyPacketConnectionEndpoint,
        matches expected: TopologyPacketConnectionEndpoint
    ) -> Bool {
        guard actual.ipAddress == expected.ipAddress else { return false }
        guard let expectedPort = expected.port else { return true }
        return actual.port == expectedPort
    }

    /// The query text that isolates the connection of a row, or nil when the row has no IPv4 connection (for example ARP).
    static func connectionQueryText(
        for row: TopologyPacketMessageRow,
        summaries: [UInt64: TopologyPacketConnectionSummary]
    ) -> String? {
        guard let packetIdentity = row.trace.packetIdentity,
              let summary = summaries[packetIdentity],
              let senderIPAddress = summary.senderIPAddress,
              let receiverIPAddress = summary.receiverIPAddress
        else { return nil }

        switch summary.protocolKind {
        case .tcp?, .udp?:
            let name = summary.protocolKind!.rawValue
            guard let sourcePort = summary.sourcePort, let destinationPort = summary.destinationPort else {
                return "\(name) \(senderIPAddress) \(TopologyPacketConnectionQuery.connectionSeparator) \(receiverIPAddress)"
            }
            return "\(name) \(senderIPAddress):\(sourcePort) \(TopologyPacketConnectionQuery.connectionSeparator) \(receiverIPAddress):\(destinationPort)"
        case .icmp?:
            return "icmp \(senderIPAddress) \(TopologyPacketConnectionQuery.connectionSeparator) \(receiverIPAddress)"
        case nil:
            return "\(senderIPAddress) \(TopologyPacketConnectionQuery.connectionSeparator) \(receiverIPAddress)"
        }
    }
}

// MARK: - Cables crossed by a frame

/// One end of a cable: a port on a node.
struct TopologyCableEndpoint: Hashable {
    let nodeID: UUID
    let portID: UUID
}

enum TopologyFramePathHighlight {
    /// Ports that physically sent the traced frame(s). Every switch flood branch and every router hop is a separate send.
    static func cableEndpoints(in steps: [TopologyPacketLayerPathStep]) -> Set<TopologyCableEndpoint> {
        Set(steps.compactMap { step -> TopologyCableEndpoint? in
            guard step.layer == .physical, step.operation == .sent, let interfaceID = step.interfaceID else {
                return nil
            }
            return TopologyCableEndpoint(nodeID: step.nodeID, portID: interfaceID)
        })
    }

    /// Same as `cableEndpoints(in:)`, computed directly from raw trace events.
    static func cableEndpoints(
        for identity: TopologyPacketCaptureIdentity,
        traces: [TopologyPacketTraceEvent]
    ) -> Set<TopologyCableEndpoint> {
        let frameIdentities: Set<UInt64>
        switch identity {
        case let .packet(value):
            frameIdentities = Set(traces.compactMap { $0.packetIdentity == value ? $0.frameIdentity : nil })
        case let .frame(value):
            frameIdentities = [value]
        case let .trace(value):
            frameIdentities = Set(traces.compactMap { $0.id == value ? $0.frameIdentity : nil })
        }
        guard !frameIdentities.isEmpty else { return [] }

        return Set(traces.compactMap { trace -> TopologyCableEndpoint? in
            guard trace.layer == .physical,
                  trace.operation == .sent,
                  let frameIdentity = trace.frameIdentity,
                  frameIdentities.contains(frameIdentity),
                  let interfaceID = trace.interfaceID
            else { return nil }
            return TopologyCableEndpoint(nodeID: trace.nodeID, portID: interfaceID)
        })
    }

    static func linkIDs(
        endpoints: Set<TopologyCableEndpoint>,
        links: [TopologyNetworkRuntimeLinkSnapshot]
    ) -> Set<UUID> {
        Set(links.compactMap { link in
            linkContains(
                endpoints: endpoints,
                source: TopologyCableEndpoint(nodeID: link.sourceNodeID, portID: link.sourcePortID),
                target: TopologyCableEndpoint(nodeID: link.targetNodeID, portID: link.targetPortID)
            ) ? link.id : nil
        })
    }

    static func linkIDs(endpoints: Set<TopologyCableEndpoint>, links: [TopologyLink]) -> Set<UUID> {
        Set(links.compactMap { link in
            linkContains(
                endpoints: endpoints,
                source: TopologyCableEndpoint(nodeID: link.sourceNodeID, portID: link.sourcePortID),
                target: TopologyCableEndpoint(nodeID: link.targetNodeID, portID: link.targetPortID)
            ) ? link.id : nil
        })
    }

    private static func linkContains(
        endpoints: Set<TopologyCableEndpoint>,
        source: TopologyCableEndpoint,
        target: TopologyCableEndpoint
    ) -> Bool {
        endpoints.contains(source) || endpoints.contains(target)
    }
}

/// Shares a short-lived cable highlight between the packet view and the network canvas.
/// Cables that were removed or reconnected since the capture simply do not match any endpoint.
final class TopologyCableHighlightCenter: ObservableObject {
    static let shared = TopologyCableHighlightCenter()
    static let defaultDurationSeconds: TimeInterval = 2.0

    @Published private(set) var endpoints: Set<TopologyCableEndpoint> = []
    /// Increments when the packet view asks to reveal the network canvas.
    @Published private(set) var revealRequestCount = 0

    private var generation = 0

    func show(
        _ endpoints: Set<TopologyCableEndpoint>,
        revealNetwork: Bool,
        durationSeconds: TimeInterval = TopologyCableHighlightCenter.defaultDurationSeconds
    ) {
        generation &+= 1
        let currentGeneration = generation
        self.endpoints = endpoints
        if revealNetwork {
            revealRequestCount &+= 1
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + durationSeconds) { [weak self] in
            guard let self, self.generation == currentGeneration else { return }
            self.endpoints = []
        }
    }

    func clear() {
        generation &+= 1
        endpoints = []
    }
}
