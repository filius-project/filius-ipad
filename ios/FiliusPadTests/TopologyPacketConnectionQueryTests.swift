import XCTest

@testable import FiliusPad

final class TopologyPacketConnectionQueryTests: XCTestCase {
    // MARK: Parser

    func testEmptyQueryIsInactive() {
        XCTAssertEqual(TopologyPacketConnectionQuery.parse("   "), .none)
        XCTAssertFalse(TopologyPacketConnectionQuery.parse("").isActive)
    }

    func testPlainTextIsLowercasedSearch() {
        XCTAssertEqual(TopologyPacketConnectionQuery.parse("  ARP "), .text("arp"))
    }

    func testConnectionWithoutProtocolOrPorts() {
        XCTAssertEqual(
            TopologyPacketConnectionQuery.parse("192.168.0.2 <-> 192.168.0.3"),
            .connection(
                protocolFilter: nil,
                first: TopologyPacketConnectionEndpoint(ipAddress: "192.168.0.2", port: nil),
                second: TopologyPacketConnectionEndpoint(ipAddress: "192.168.0.3", port: nil)
            )
        )
    }

    func testConnectionWithProtocolAndPorts() {
        XCTAssertEqual(
            TopologyPacketConnectionQuery.parse("TCP 192.168.0.2:49152 <-> 192.168.0.3:80"),
            .connection(
                protocolFilter: .tcp,
                first: TopologyPacketConnectionEndpoint(ipAddress: "192.168.0.2", port: 49152),
                second: TopologyPacketConnectionEndpoint(ipAddress: "192.168.0.3", port: 80)
            )
        )
    }

    func testConnectionWithOnlyOnePort() {
        XCTAssertEqual(
            TopologyPacketConnectionQuery.parse("udp 10.0.0.1<->10.0.0.53:53"),
            .connection(
                protocolFilter: .udp,
                first: TopologyPacketConnectionEndpoint(ipAddress: "10.0.0.1", port: nil),
                second: TopologyPacketConnectionEndpoint(ipAddress: "10.0.0.53", port: 53)
            )
        )
    }

    func testInvalidConnections() {
        let invalidQueries = [
            "icmp 10.0.0.1:5 <-> 10.0.0.2",
            "10.0.0.1 <->",
            "<-> 10.0.0.2",
            "10.0.0.256 <-> 10.0.0.2",
            "10.0.0.1 <-> 10.0.0.2:70000",
            "smtp 10.0.0.1 <-> 10.0.0.2",
            "10.0.0.1 <-> 10.0.0.2 <-> 10.0.0.3",
            "10.0.0 <-> 10.0.0.2",
        ]
        for query in invalidQueries {
            XCTAssertEqual(TopologyPacketConnectionQuery.parse(query), .invalid, query)
        }
    }

    // MARK: Row filtering

    func testTextSearchMatchesSourceDestinationProtocolAndDetail() {
        let rows = [
            row(id: 1, packet: nil, source: "AA:BB", destination: "FF:FF", protocolName: "ARP", detail: "who-has"),
            row(id: 2, packet: 7, source: "10.0.0.1", destination: "10.0.0.2", protocolName: "ICMP", detail: "echo"),
        ]
        let filtered = TopologyPacketConnectionFilter.filter(rows, query: .parse("arp"), summaries: [:])
        XCTAssertEqual(filtered.map(\.id), [1])
        XCTAssertEqual(
            TopologyPacketConnectionFilter.filter(rows, query: .parse("10.0.0.2"), summaries: [:]).map(\.id),
            [2]
        )
    }

    func testConnectionFilterMatchesBothDirectionsAndPorts() {
        let rows = tcpConversationRows()
        let summaries = TopologyPacketConnectionFilter.summaries(for: rows)

        let both = TopologyPacketConnectionFilter.filter(
            rows,
            query: .parse("tcp 10.0.0.1:49152 <-> 10.0.0.2:80"),
            summaries: summaries
        )
        XCTAssertEqual(Set(both.map(\.id)), [10, 11, 20, 21])

        let reversed = TopologyPacketConnectionFilter.filter(
            rows,
            query: .parse("10.0.0.2:80 <-> 10.0.0.1"),
            summaries: summaries
        )
        XCTAssertEqual(Set(reversed.map(\.id)), [10, 11, 20, 21])

        let wrongPort = TopologyPacketConnectionFilter.filter(
            rows,
            query: .parse("tcp 10.0.0.1 <-> 10.0.0.2:8080"),
            summaries: summaries
        )
        XCTAssertTrue(wrongPort.isEmpty)

        let wrongProtocol = TopologyPacketConnectionFilter.filter(
            rows,
            query: .parse("udp 10.0.0.1 <-> 10.0.0.2"),
            summaries: summaries
        )
        XCTAssertTrue(wrongProtocol.isEmpty)
    }

    func testInvalidQueryShowsNoRows() {
        let rows = tcpConversationRows()
        XCTAssertTrue(TopologyPacketConnectionFilter.filter(rows, query: .invalid, summaries: [:]).isEmpty)
    }

    func testConnectionQueryTextForRow() {
        let rows = tcpConversationRows()
        let summaries = TopologyPacketConnectionFilter.summaries(for: rows)
        XCTAssertEqual(
            TopologyPacketConnectionFilter.connectionQueryText(for: rows[0], summaries: summaries),
            "tcp 10.0.0.1:49152 <-> 10.0.0.2:80"
        )
        let arp = row(id: 99, packet: nil, source: "AA", destination: "BB", protocolName: "ARP", detail: "")
        XCTAssertNil(TopologyPacketConnectionFilter.connectionQueryText(for: arp, summaries: summaries))
    }

    // MARK: Cable path

    func testUnicastPathThroughSwitchHighlightsTwoCables() {
        let pcA = UUID(), pcB = UUID(), pcC = UUID(), switchNode = UUID()
        let portA = UUID(), portB = UUID(), portC = UUID()
        let switchToA = UUID(), switchToB = UUID(), switchToC = UUID()
        let links = [
            link(pcA, portA, switchNode, switchToA),
            link(switchNode, switchToB, pcB, portB),
            link(pcC, portC, switchNode, switchToC),
        ]
        let traces = [
            trace(id: 1, frame: 5, packet: 9, node: pcA, interface: portA, layer: .physical, operation: .sent),
            trace(id: 2, frame: 5, packet: 9, node: switchNode, interface: switchToA, layer: .dataLink, operation: .accepted),
            trace(id: 3, frame: 5, packet: 9, node: switchNode, interface: switchToB, layer: .dataLink, operation: .forwarded),
            trace(id: 4, frame: 5, packet: 9, node: switchNode, interface: switchToB, layer: .physical, operation: .sent),
            trace(id: 5, frame: 6, packet: 10, node: pcC, interface: portC, layer: .physical, operation: .sent),
        ]

        let endpoints = TopologyFramePathHighlight.cableEndpoints(for: .packet(9), traces: traces)
        XCTAssertEqual(
            TopologyFramePathHighlight.linkIDs(endpoints: endpoints, links: links),
            [links[0].id, links[1].id]
        )
    }

    func testBroadcastFloodHighlightsEveryBranch() {
        let pcA = UUID(), pcB = UUID(), pcC = UUID(), switchNode = UUID()
        let portA = UUID(), portB = UUID(), portC = UUID()
        let switchToA = UUID(), switchToB = UUID(), switchToC = UUID()
        let links = [
            link(pcA, portA, switchNode, switchToA),
            link(switchNode, switchToB, pcB, portB),
            link(switchNode, switchToC, pcC, portC),
        ]
        let traces = [
            trace(id: 1, frame: 3, packet: nil, node: pcA, interface: portA, layer: .physical, operation: .sent),
            trace(id: 2, frame: 3, packet: nil, node: switchNode, interface: switchToB, layer: .physical, operation: .sent),
            trace(id: 3, frame: 3, packet: nil, node: switchNode, interface: switchToC, layer: .physical, operation: .sent),
        ]

        let endpoints = TopologyFramePathHighlight.cableEndpoints(for: .frame(3), traces: traces)
        XCTAssertEqual(
            TopologyFramePathHighlight.linkIDs(endpoints: endpoints, links: links),
            Set(links.map(\.id))
        )
    }

    func testRoutedPacketHighlightsEveryHopAcrossNewFrames() {
        let pcA = UUID(), router = UUID(), pcB = UUID()
        let portA = UUID(), routerLeft = UUID(), routerRight = UUID(), portB = UUID()
        let unrelatedPC = UUID(), unrelatedPort = UUID(), routerSpare = UUID()
        let links = [
            link(pcA, portA, router, routerLeft),
            link(router, routerRight, pcB, portB),
            link(unrelatedPC, unrelatedPort, router, routerSpare),
        ]
        let traces = [
            trace(id: 1, frame: 11, packet: 40, node: pcA, interface: portA, layer: .physical, operation: .sent),
            trace(id: 2, frame: 11, packet: 40, node: router, interface: routerLeft, layer: .network, operation: .received),
            trace(id: 3, frame: 12, packet: 40, node: router, interface: routerRight, layer: .network, operation: .forwarded),
            trace(id: 4, frame: 12, packet: 40, node: router, interface: routerRight, layer: .physical, operation: .sent),
        ]

        let endpoints = TopologyFramePathHighlight.cableEndpoints(for: .packet(40), traces: traces)
        XCTAssertEqual(
            TopologyFramePathHighlight.linkIDs(endpoints: endpoints, links: links),
            [links[0].id, links[1].id]
        )
    }

    func testLayerPathStepsGiveSameEndpointsAsTraces() {
        let node = UUID(), port = UUID()
        let step = TopologyPacketLayerPathStep(
            id: 1,
            ordinal: 1,
            timeMilliseconds: 0,
            nodeID: node,
            nodeName: "PC",
            interfaceID: port,
            interfaceName: nil,
            direction: .outbound,
            layer: .physical,
            operation: .sent,
            beforeHeaders: [],
            afterHeaders: [],
            detail: nil
        )
        XCTAssertEqual(
            TopologyFramePathHighlight.cableEndpoints(in: [step]),
            [TopologyCableEndpoint(nodeID: node, portID: port)]
        )
    }

    // MARK: Helpers

    private func tcpConversationRows() -> [TopologyPacketMessageRow] {
        let requestHeaders = [
            TopologyPacketHeaderField(name: "senderIP", value: "10.0.0.1"),
            TopologyPacketHeaderField(name: "receiverIP", value: "10.0.0.2"),
            TopologyPacketHeaderField(name: "ttl", value: "64"),
            TopologyPacketHeaderField(name: "protocol", value: "6"),
        ]
        let requestPorts = [
            TopologyPacketHeaderField(name: "sourcePort", value: "49152"),
            TopologyPacketHeaderField(name: "destinationPort", value: "80"),
        ]
        let replyHeaders = [
            TopologyPacketHeaderField(name: "senderIP", value: "10.0.0.2"),
            TopologyPacketHeaderField(name: "receiverIP", value: "10.0.0.1"),
            TopologyPacketHeaderField(name: "ttl", value: "64"),
            TopologyPacketHeaderField(name: "protocol", value: "6"),
        ]
        let replyPorts = [
            TopologyPacketHeaderField(name: "sourcePort", value: "80"),
            TopologyPacketHeaderField(name: "destinationPort", value: "49152"),
        ]
        let otherHeaders = [
            TopologyPacketHeaderField(name: "senderIP", value: "10.0.0.1"),
            TopologyPacketHeaderField(name: "receiverIP", value: "10.0.0.2"),
            TopologyPacketHeaderField(name: "ttl", value: "64"),
            TopologyPacketHeaderField(name: "protocol", value: "6"),
        ]
        let otherPorts = [
            TopologyPacketHeaderField(name: "sourcePort", value: "49153"),
            TopologyPacketHeaderField(name: "destinationPort", value: "443"),
        ]
        return [
            row(id: 10, packet: 1, layer: .network, headers: requestHeaders),
            row(id: 11, packet: 1, layer: .transport, headers: requestPorts),
            row(id: 20, packet: 2, layer: .network, headers: replyHeaders),
            row(id: 21, packet: 2, layer: .transport, headers: replyPorts),
            row(id: 30, packet: 3, layer: .network, headers: otherHeaders),
            row(id: 31, packet: 3, layer: .transport, headers: otherPorts),
        ]
    }

    private func row(
        id: UInt64,
        packet: UInt64?,
        source: String = "-",
        destination: String = "-",
        protocolName: String = "TCP",
        detail: String = "",
        layer: TopologyPacketTraceLayer = .network,
        headers: [TopologyPacketHeaderField] = []
    ) -> TopologyPacketMessageRow {
        TopologyPacketMessageRow(
            id: id,
            number: Int(id),
            timeMilliseconds: id,
            source: source,
            destination: destination,
            protocolName: protocolName,
            layerName: "Layer",
            detail: detail,
            trace: TopologyPacketTraceEvent(
                id: id,
                timeMilliseconds: id,
                frameIdentity: id,
                packetIdentity: packet,
                nodeID: UUID(),
                interfaceID: UUID(),
                direction: .outbound,
                layer: layer,
                operation: .sent,
                beforeHeaders: [],
                afterHeaders: headers,
                detail: nil
            )
        )
    }

    private func trace(
        id: UInt64,
        frame: UInt64?,
        packet: UInt64?,
        node: UUID,
        interface: UUID?,
        layer: TopologyPacketTraceLayer,
        operation: TopologyPacketTraceOperation
    ) -> TopologyPacketTraceEvent {
        TopologyPacketTraceEvent(
            id: id,
            timeMilliseconds: id,
            frameIdentity: frame,
            packetIdentity: packet,
            nodeID: node,
            interfaceID: interface,
            direction: .outbound,
            layer: layer,
            operation: operation,
            beforeHeaders: [],
            afterHeaders: [],
            detail: nil
        )
    }

    private func link(_ sourceNode: UUID, _ sourcePort: UUID, _ targetNode: UUID, _ targetPort: UUID) -> TopologyNetworkRuntimeLinkSnapshot {
        TopologyNetworkRuntimeLinkSnapshot(
            id: UUID(),
            sourceNodeID: sourceNode,
            sourcePortID: sourcePort,
            targetNodeID: targetNode,
            targetPortID: targetPort
        )
    }
}
