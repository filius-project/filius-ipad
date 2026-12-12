import XCTest
@testable import FiliusPad

final class FiliusLayerLensTests: XCTestCase {
    private func subnet(_ ip: String, _ mask: String) -> FiliusIPv4Subnet {
        FiliusIPv4Subnet(ipAddress: ip, subnetMask: mask)!
    }

    func testSubnetParsing() {
        XCTAssertEqual(subnet("192.168.0.10", "255.255.255.0").label, "192.168.0.0/24")
        XCTAssertEqual(subnet("10.1.2.3", "255.255.0.0").label, "10.1.0.0/16")
        XCTAssertNil(FiliusIPv4Subnet(ipAddress: "", subnetMask: "255.255.255.0"))
        XCTAssertNil(FiliusIPv4Subnet(ipAddress: "0.0.0.0", subnetMask: "255.255.255.0"))
        XCTAssertNil(FiliusIPv4Subnet(ipAddress: "10.0.0.1", subnetMask: "255.0.255.0"))
        XCTAssertNil(FiliusIPv4Subnet(ipAddress: "10.0.0.256", subnetMask: "255.255.255.0"))
    }

    func testZonesKeepRouterOutsideAndPullSwitchesIn() {
        let (pcA, pcB, switchA, switchA2, router, server, noIP) = (UUID(), UUID(), UUID(), UUID(), UUID(), UUID(), UUID())
        let netA = subnet("192.168.0.10", "255.255.255.0")
        let netB = subnet("10.0.0.20", "255.255.255.0")

        let zones = FiliusSubnetZones.zones(
            subnetsByNode: [pcA: [netA], pcB: [netA], router: [netA, netB], server: [netB]],
            links: [(pcA, switchA), (switchA, switchA2), (pcB, switchA2), (switchA2, router), (router, server), (noIP, switchA)],
            switchIDs: [switchA, switchA2]
        )

        XCTAssertEqual(zones.map(\.subnet), [netB, netA])
        XCTAssertEqual(zones.first { $0.subnet == netA }?.nodeIDs, [pcA, pcB, switchA, switchA2])
        XCTAssertEqual(zones.first { $0.subnet == netB }?.nodeIDs, [server])
    }

    func testOverlappingNetworksStaySeparateAndMixedSwitchJoinsNone() {
        let (wide, narrow, hub) = (UUID(), UUID(), UUID())
        let slash16 = subnet("10.0.5.1", "255.255.0.0")
        let slash24 = subnet("10.0.1.1", "255.255.255.0")

        let zones = FiliusSubnetZones.zones(
            subnetsByNode: [wide: [slash16], narrow: [slash24]],
            links: [(wide, hub), (narrow, hub)],
            switchIDs: [hub]
        )

        XCTAssertEqual(zones.map(\.subnet), [slash16, slash24])
        XCTAssertFalse(zones.contains { $0.nodeIDs.contains(hub) })
    }

    /// Lens lines on the "zwei Rechnernetze" sample: what students see under each device.
    func testLensLinesOnSampleProject() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/FLS/zwei_rechnernetze_komplett.fls")
        let state = try TopologyProjectStore.importFiliusArchiveDocument(Data(contentsOf: url)).project.state
        func node(_ name: String) throws -> TopologyNode {
            try XCTUnwrap(state.graph.nodes.first { state.displayLabel(for: $0) == name }, name)
        }

        XCTAssertEqual(state.lensLines(for: try node("Notebook 1.10"), lens: .network), ["141.99.1.10"])
        XCTAssertEqual(Set(state.lensLines(for: try node("Vermittlungsrechner"), lens: .network)), ["141.99.1.1", "141.99.2.1"])
        XCTAssertEqual(state.lensLines(for: try node("Switch 1"), lens: .dataLink), [], "Switches have no MAC line")
        XCTAssertEqual(state.lensLines(for: try node("Notebook 1.10"), lens: .dataLink).count, 1)
        XCTAssertTrue(state.lensLines(for: try node("DNS-Server 2.10"), lens: .transport).first?.contains("UDP 53") == true)
        XCTAssertEqual(state.lensSubnetZones.map(\.subnet.label), ["141.99.1.0/24", "141.99.2.0/24"])
    }
}
