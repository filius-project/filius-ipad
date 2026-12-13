import SwiftUI

/// An IPv4 network such as 192.168.0.0/24.
struct FiliusIPv4Subnet: Hashable, Comparable {
    let network: UInt32
    let prefixLength: Int

    init?(ipAddress: String, subnetMask: String) {
        guard let ip = Self.parse(ipAddress), ip != 0, let mask = Self.parse(subnetMask), mask != 0 else { return nil }
        // Only contiguous masks (255.255.255.0, not 255.0.255.0).
        guard mask.leadingZeroBitCount == 0, (~mask & (~mask &+ 1)) == 0 else { return nil }
        network = ip & mask
        prefixLength = mask.nonzeroBitCount
    }

    var label: String {
        let octets = (0..<4).map { String((network >> (24 - 8 * $0)) & 0xFF) }
        return octets.joined(separator: ".") + "/\(prefixLength)"
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.network, lhs.prefixLength) < (rhs.network, rhs.prefixLength)
    }

    private static func parse(_ value: String) -> UInt32? {
        let parts = value.trimmingCharacters(in: .whitespaces).split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        return parts.reduce(UInt32(0)) { result, part in
            guard let result, let octet = UInt8(part) else { return nil }
            return (result << 8) | UInt32(octet)
        }
    }
}

/// One coloured area of the IP lens: the devices of one network.
struct FiliusSubnetZone: Equatable {
    let subnet: FiliusIPv4Subnet
    let nodeIDs: Set<UUID>
}

enum FiliusSubnetZones {
    /// Groups devices by network. A device with addresses in several networks (a router)
    /// joins no zone, because it sits between them. A switch has no address, so it joins
    /// the one network its cabled devices share, through any chain of switches.
    static func zones(
        subnetsByNode: [UUID: Set<FiliusIPv4Subnet>],
        links: [(UUID, UUID)],
        switchIDs: Set<UUID>
    ) -> [FiliusSubnetZone] {
        var members: [FiliusIPv4Subnet: Set<UUID>] = [:]
        for (nodeID, subnets) in subnetsByNode where subnets.count == 1 {
            members[subnets.first!, default: []].insert(nodeID)
        }

        var neighbours: [UUID: [UUID]] = [:]
        for (a, b) in links {
            neighbours[a, default: []].append(b)
            neighbours[b, default: []].append(a)
        }

        var visited: Set<UUID> = []
        for start in switchIDs.sorted(by: { $0.uuidString < $1.uuidString }) where !visited.contains(start) {
            // One cluster of directly cabled switches, and the networks of its single-network devices.
            var cluster: Set<UUID> = []
            var networks: Set<FiliusIPv4Subnet> = []
            var queue = [start]
            while let current = queue.popLast() {
                guard cluster.insert(current).inserted else { continue }
                for next in neighbours[current, default: []] {
                    if switchIDs.contains(next) {
                        queue.append(next)
                    } else if let subnets = subnetsByNode[next], subnets.count == 1 {
                        networks.insert(subnets.first!)
                    }
                }
            }
            visited.formUnion(cluster)
            if networks.count == 1 {
                members[networks.first!, default: []].formUnion(cluster)
            }
        }

        return members.keys.sorted().map { FiliusSubnetZone(subnet: $0, nodeIDs: members[$0]!) }
    }
}

extension TopologyEditorState {
    /// The networks each device has an address in. A DHCP lease wins over the static address,
    /// as on the canvas label.
    var lensSubnetsByNode: [UUID: Set<FiliusIPv4Subnet>] {
        var result: [UUID: Set<FiliusIPv4Subnet>] = [:]
        for node in graph.nodes {
            if let config = runtimeDHCPLeaseByNodeID[node.id] ?? runtimeDeviceConfigurations[node.id],
               let subnet = FiliusIPv4Subnet(ipAddress: config.ipAddress, subnetMask: config.subnetMask) {
                result[node.id, default: []].insert(subnet)
            }
        }
        for (key, config) in runtimeInterfaceConfigurations {
            if let subnet = FiliusIPv4Subnet(ipAddress: config.ipAddress, subnetMask: config.subnetMask) {
                result[key.nodeID, default: []].insert(subnet)
            }
        }
        return result
    }

    var lensSubnetZones: [FiliusSubnetZone] {
        FiliusSubnetZones.zones(
            subnetsByNode: lensSubnetsByNode,
            links: graph.links.map { ($0.sourceNodeID, $0.targetNodeID) },
            switchIDs: Set(graph.nodes.filter { $0.kind == .networkSwitch }.map(\.id))
        )
    }

    /// The short lines under a device's name for the chosen lens.
    func lensLines(for node: TopologyNode, lens: FiliusLayer) -> [String] {
        switch lens {
        case .physical:
            let cabled = node.ports.filter(\.isOccupied).count
            return node.ports.isEmpty ? [] : [FiliusLocalization.t("lens.line.ports", cabled, node.ports.count)]
        case .dataLink:
            guard node.kind != .networkSwitch else { return [] }
            return node.ports.map(\.effectiveMACAddress).filter { !$0.isEmpty }.prefix(3).map { $0 }
        case .network:
            let interfaces = node.ports.compactMap {
                runtimeInterfaceConfigurations[TopologyRuntimeInterfaceKey(nodeID: node.id, portID: $0.id)]?.ipAddress
            }
            let host = (runtimeDHCPLeaseByNodeID[node.id] ?? runtimeDeviceConfigurations[node.id])?.ipAddress
            return (interfaces.isEmpty ? [host].compactMap { $0 } : interfaces)
                .filter { !$0.isEmpty && $0 != "0.0.0.0" }
                .prefix(3).map { $0 }
        case .transport:
            let ports = lensListeningPorts(for: node.id)
            return ports.isEmpty ? [] : [ports.joined(separator: " · ")]
        case .application:
            let names = (runtimeInstalledProgramsByNodeID[node.id] ?? [])
                .filter { $0 != .commandPrompt && $0 != .fileExplorer }
                .map(\.desktopName)
                .sorted()
            return names.isEmpty ? [] : [names.prefix(2).joined(separator: ", ") + (names.count > 2 ? " +\(names.count - 2)" : "")]
        }
    }

    /// Server ports a device offers, from the server apps installed on it.
    private func lensListeningPorts(for nodeID: UUID) -> [String] {
        let installed = runtimeInstalledProgramsByNodeID[nodeID] ?? []
        var ports: [String] = []
        if installed.contains(.webServer) { ports.append("TCP 80") }
        if installed.contains(.emailServer) { ports += ["TCP 25", "TCP 110"] }
        if let echo = runtimeEchoServerByNodeID[nodeID] { ports.append("TCP \(echo.port)") }
        if installed.contains(.dnsServer) { ports.append("UDP 53") }
        if installed.contains(.dhcpServer) { ports.append("UDP 67") }
        return ports
    }
}

// MARK: - Views

extension FiliusLayer {
    var lensTitle: String { FiliusLocalization.t("lens.layer.\(rawValue)") }
}

/// The small "L3" chip, on lens buttons and on device tiles.
struct FiliusLayerBadge: View {
    let layer: FiliusLayer
    var onTint = false

    var body: some View {
        Text(layer.badge)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(onTint ? Color.white.opacity(0.25) : layer.color,
                        in: RoundedRectangle(cornerRadius: FiliusTheme.Radius.badge, style: .continuous))
    }
}

/// Off, L1 Cables, L2 MAC, L3 IP, L4 Ports, L7 Apps (Figma R1, "layer lens").
struct FiliusLensPill: View {
    @Binding var lens: FiliusLayer?

    var body: some View {
        HStack(spacing: 4) {
            Button { lens = nil } label: {
                HStack(spacing: 6) {
                    Image(systemName: FiliusSymbol.lensOff.rawValue).font(.system(size: 12, weight: .semibold))
                    Text(FiliusLocalization.t("lens.off")).font(.system(size: 14, weight: .medium))
                }
                .foregroundStyle(FiliusTheme.secondaryText)
                .padding(.horizontal, 14)
                .frame(height: 44)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("lens.option.off")
            .accessibilityAddTraits(lens == nil ? .isSelected : [])

            Rectangle().fill(FiliusTheme.secondaryText.opacity(0.3)).frame(width: 1, height: 24)

            ForEach(FiliusLayer.allCases) { layer in
                let isSelected = lens == layer
                Button { lens = isSelected ? nil : layer } label: {
                    HStack(spacing: 7) {
                        FiliusLayerBadge(layer: layer, onTint: isSelected)
                        Text(layer.lensTitle).font(.system(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(isSelected ? Color.white : FiliusTheme.ink)
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .contentShape(Rectangle())
                    .background(isSelected ? layer.color : .clear,
                                in: RoundedRectangle(cornerRadius: FiliusTheme.Radius.bar, style: .continuous))
                }
                .accessibilityIdentifier("lens.option.\(layer.badge)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .buttonStyle(.plain)
        .lineLimit(1)
        .fixedSize()
        .padding(6)
        .filiusGlass(cornerRadius: FiliusTheme.Radius.pill)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(FiliusLocalization.t("lens.accessibility"))
    }
}

/// The short explanation in the top-right corner while a lens is on.
struct FiliusLensHint: View {
    let lens: FiliusLayer

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(FiliusLocalization.t("lens.hint.title.\(lens.rawValue)"))
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(lens.color)
            Text(FiliusLocalization.t("lens.hint.body.\(lens.rawValue)"))
                .font(.system(size: 13))
                .foregroundStyle(FiliusTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(15)
        .frame(width: 190, alignment: .leading)
        .filiusGlass(cornerRadius: FiliusTheme.Radius.bar)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("lens.hint")
    }
}

/// Dashed rounded areas behind the devices of each network (IP lens).
struct FiliusLensZonesLayer: View {
    let state: TopologyEditorState

    private static let palette: [UInt32] = [0x2563EB, 0x16A34A, 0xDB2777, 0x0891B2, 0xCA8A04, 0x7C3AED]

    var body: some View {
        let positions = Dictionary(uniqueKeysWithValues: state.graph.nodes.map { ($0.id, state.viewport.worldToScreen($0.position)) })
        let scale = state.viewport.scale
        ZStack(alignment: .topLeading) {
            ForEach(Array(state.lensSubnetZones.enumerated()), id: \.offset) { index, zone in
                let points = zone.nodeIDs.compactMap { positions[$0] }
                if let minX = points.map(\.x).min(), let maxX = points.map(\.x).max(),
                   let minY = points.map(\.y).min(), let maxY = points.map(\.y).max() {
                    let color = Color(hex: Self.palette[index % Self.palette.count])
                    // Room for the 60 pt tile, its name and two lens lines.
                    let rect = CGRect(x: minX - 48 * scale, y: minY - 48 * scale,
                                      width: maxX - minX + 96 * scale, height: maxY - minY + 120 * scale)
                    let letter = String(UnicodeScalar(UInt8(65 + index % 26)))

                    RoundedRectangle(cornerRadius: 40 * scale, style: .continuous)
                        .fill(color.opacity(0.07))
                        .overlay {
                            RoundedRectangle(cornerRadius: 40 * scale, style: .continuous)
                                .strokeBorder(color.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                        }
                        .frame(width: rect.width, height: rect.height)
                        .offset(x: rect.minX, y: rect.minY)

                    HStack(spacing: 6) {
                        Circle().fill(color).frame(width: 8, height: 8)
                        Text(FiliusLocalization.t("lens.zone.title", letter, zone.subnet.label))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(color)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(FiliusTheme.panel.opacity(0.85), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .fixedSize()
                    .offset(x: rect.minX + 18, y: rect.minY - 14)
                    .accessibilityIdentifier("lens.zone.\(zone.subnet.label)")
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
    }
}
