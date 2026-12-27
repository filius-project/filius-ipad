import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct TopologyDesignPortDetail: Identifiable, Equatable {
    let id: UUID
    let role: String
    let isOccupied: Bool
    let connectionDescription: String
}

struct TopologyDesignDeviceConfigurationDraft: Equatable {
    let nodeID: UUID
    var displayName: String
    var hostLabelPolicy: TopologyHostLabelPolicy
    var ipAddress: String
    var subnetMask: String
    var defaultGateway: String
    var dnsServer: String
    var interfaceConfigurations: [TopologyDesignInterfaceConfiguration]
    var switchSSID: String
    var switchRetentionSeconds: String
    var remoteLinkPairIdentifier: String
    var remoteLinkLatencyMilliseconds: String
    var remoteLinkEnabled: Bool
    var remoteLinkTransportMode: TopologyRemoteLinkTransportMode
    var remoteLinkLANRole: TopologyRemoteLinkLANRole
    var remoteLinkLANPort: String
    var remoteLinkLANJoinMethod: TopologyRemoteLinkLANJoinMethod
    var remoteLinkLANRemoteHost: String
    var remoteLinkLANRemotePort: String
    var wirelessEnabled: Bool
    var wirelessSSID: String

    init(
        node: TopologyNode,
        deviceConfiguration: TopologyRuntimeDeviceConfiguration?,
        interfaceConfigurations: [TopologyDesignInterfaceConfiguration],
        switchConfiguration: TopologySwitchConfiguration?,
        remoteLinkConfiguration: TopologyRemoteLinkConfiguration?,
        hostWirelessConfiguration: TopologyHostWirelessConfiguration,
        availableSSIDs: [String]
    ) {
        nodeID = node.id
        displayName = node.displayName
        hostLabelPolicy = node.hostLabelPolicy
        ipAddress = deviceConfiguration?.ipAddress ?? ""
        subnetMask = deviceConfiguration?.subnetMask ?? ""
        defaultGateway = deviceConfiguration?.defaultGateway ?? ""
        dnsServer = deviceConfiguration?.dnsServer ?? ""
        self.interfaceConfigurations = interfaceConfigurations
        switchSSID = switchConfiguration?.ssid ?? ""
        switchRetentionSeconds = String(
            (switchConfiguration?.retentionTimeMilliseconds
                ?? TopologySwitchConfiguration.defaultRetentionTimeMilliseconds) / 1_000
        )
        let effectiveRemoteLinkConfiguration = remoteLinkConfiguration
            ?? TopologyRemoteLinkConfiguration.defaultConfiguration(nodeID: node.id)
        remoteLinkPairIdentifier = effectiveRemoteLinkConfiguration.pairIdentifier
        remoteLinkLatencyMilliseconds = String(effectiveRemoteLinkConfiguration.latencyMilliseconds)
        remoteLinkEnabled = effectiveRemoteLinkConfiguration.isEnabled
        remoteLinkTransportMode = effectiveRemoteLinkConfiguration.transportMode
        remoteLinkLANRole = effectiveRemoteLinkConfiguration.lanRole
        remoteLinkLANPort = String(effectiveRemoteLinkConfiguration.lanPort)
        remoteLinkLANJoinMethod = effectiveRemoteLinkConfiguration.lanJoinMethod
        remoteLinkLANRemoteHost = effectiveRemoteLinkConfiguration.lanRemoteHost
        remoteLinkLANRemotePort = String(effectiveRemoteLinkConfiguration.lanRemotePort)
        wirelessEnabled = hostWirelessConfiguration.isEnabled
        wirelessSSID = hostWirelessConfiguration.ssid.isEmpty
            ? availableSSIDs.first ?? ""
            : hostWirelessConfiguration.ssid
    }

    func isValid(
        for node: TopologyNode,
        availableSSIDs: [String],
        lanReleasePolicy: TopologyRemoteLinkLANReleaseGate.Policy = TopologyRemoteLinkLANReleaseGate.current
    ) -> Bool {
        guard !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return false
        }
        switch node.kind {
        case .pc, .notebook:
            return Self.isIPv4(ipAddress)
                && Self.isSubnetMask(subnetMask)
                && Self.isOptionalIPv4(defaultGateway)
                && Self.isOptionalIPv4(dnsServer)
                && (!wirelessEnabled || availableSSIDs.contains(wirelessSSID))
        case .router:
            return interfacesAreValid(for: node)
        case .gateway:
            return interfacesAreValid(for: node)
                && Self.isOptionalIPv4(defaultGateway)
                && Self.isOptionalIPv4(dnsServer)
        case .networkSwitch:
            return Self.isValidSSID(switchSSID) && retentionMilliseconds != nil
        case .remoteLink:
            guard !remoteLinkPairIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  remoteLinkLatencyMillisecondsValue != nil else { return false }
            guard remoteLinkTransportMode == .localNetwork else { return true }
            guard lanReleasePolicy.isEnabled else { return true }
            if remoteLinkLANRole == .host {
                return remoteLinkLANPortValue != nil
            }
            if remoteLinkLANJoinMethod == .bonjour {
                return true
            }
            return !remoteLinkLANRemoteHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && remoteLinkLANRemotePortValue != nil
        case .unsupported:
            return false
        }
    }

    func deviceConfiguration(for node: TopologyNode) -> TopologyRuntimeDeviceConfiguration? {
        switch node.kind {
        case .pc, .notebook:
            return TopologyRuntimeDeviceConfiguration(
                ipAddress: ipAddress,
                subnetMask: subnetMask,
                defaultGateway: defaultGateway,
                dnsServer: dnsServer
            )
        case .gateway:
            let wan = interfaceConfigurations.first
            return TopologyRuntimeDeviceConfiguration(
                ipAddress: wan?.ipAddress ?? "",
                subnetMask: wan?.subnetMask ?? "",
                defaultGateway: defaultGateway,
                dnsServer: dnsServer
            )
        case .router, .networkSwitch, .remoteLink, .unsupported:
            return nil
        }
    }

    func switchConfiguration(for node: TopologyNode) -> TopologySwitchConfiguration? {
        guard node.kind == .networkSwitch, let retentionMilliseconds else { return nil }
        return TopologySwitchConfiguration(
            ssid: switchSSID,
            retentionTimeMilliseconds: retentionMilliseconds
        )
    }

    func remoteLinkConfiguration(for node: TopologyNode) -> TopologyRemoteLinkConfiguration? {
        guard node.kind == .remoteLink, let latencyMilliseconds = remoteLinkLatencyMillisecondsValue else {
            return nil
        }
        return TopologyRemoteLinkConfiguration(
            pairIdentifier: remoteLinkPairIdentifier.trimmingCharacters(in: .whitespacesAndNewlines),
            latencyMilliseconds: latencyMilliseconds,
            isEnabled: remoteLinkEnabled,
            transportMode: remoteLinkTransportMode,
            lanRole: remoteLinkLANRole,
            lanPort: remoteLinkLANPortValue ?? TopologyRemoteLinkConfiguration.defaultLANPort,
            lanJoinMethod: remoteLinkLANJoinMethod,
            lanRemoteHost: remoteLinkLANRemoteHost.trimmingCharacters(in: .whitespacesAndNewlines),
            lanRemotePort: remoteLinkLANRemotePortValue ?? TopologyRemoteLinkConfiguration.defaultLANPort
        )
    }

    func hostWirelessConfiguration(for node: TopologyNode) -> TopologyHostWirelessConfiguration? {
        guard node.kind.isPCClassEndpoint else { return nil }
        return TopologyHostWirelessConfiguration(
            isEnabled: wirelessEnabled,
            ssid: wirelessEnabled ? wirelessSSID : ""
        )
    }

    var retentionMilliseconds: UInt64? {
        guard let seconds = UInt64(switchRetentionSeconds),
              seconds <= UInt64.max / 1_000 else { return nil }
        return seconds * 1_000
    }

    var remoteLinkLatencyMillisecondsValue: UInt64? {
        UInt64(remoteLinkLatencyMilliseconds.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    var remoteLinkLANPortValue: UInt16? {
        guard let port = UInt16(remoteLinkLANPort.trimmingCharacters(in: .whitespacesAndNewlines)), port > 0 else { return nil }
        return port
    }

    var remoteLinkLANRemotePortValue: UInt16? {
        guard let port = UInt16(remoteLinkLANRemotePort.trimmingCharacters(in: .whitespacesAndNewlines)), port > 0 else { return nil }
        return port
    }

    private func interfacesAreValid(for node: TopologyNode) -> Bool {
        interfaceConfigurations.count == node.ports.count
            && interfaceConfigurations.allSatisfy {
                Self.isIPv4($0.ipAddress) && Self.isSubnetMask($0.subnetMask)
            }
    }

    static func isValidSSID(_ value: String) -> Bool {
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return !normalized.isEmpty
            && normalized.unicodeScalars.allSatisfy { (UInt32(0x20)...UInt32(0x7e)).contains($0.value) }
    }

    static func isOptionalIPv4(_ value: String) -> Bool {
        value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isIPv4(value)
    }

    static func isIPv4(_ value: String) -> Bool {
        let segments = value.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: ".", omittingEmptySubsequences: false)
        return segments.count == 4 && segments.allSatisfy { segment in
            !segment.isEmpty && segment.allSatisfy(\.isNumber) && UInt8(String(segment)) != nil
        }
    }

    static func isSubnetMask(_ value: String) -> Bool {
        let segments = value.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: ".", omittingEmptySubsequences: false)
        guard segments.count == 4 else { return false }
        let octets = segments.compactMap { UInt8(String($0)) }
        guard octets.count == 4 else { return false }
        let mask = octets.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        let inverted = ~mask
        return (inverted & (inverted &+ 1)) == 0
    }
}

struct TopologyDesignDeviceConfigurationEditor: View {
    enum Presentation: Equatable {
        case sheet
        case inspector
        /// Redesign: no Save/Cancel bar; onSave runs whenever the draft settles.
        case liveInspector
    }

    let node: TopologyNode
    @Binding var draft: TopologyDesignDeviceConfigurationDraft
    @FocusState private var focusedAddressField: String?
    let availableSSIDs: [String]
    let portDetails: [TopologyDesignPortDetail]
    let presentation: Presentation
    let onSave: () -> Void
    let onCancel: () -> Void

    var body: some View {
        switch presentation {
        case .sheet:
            NavigationStack {
                configurationForm
                    .navigationTitle(FiliusLocalization.t("inspector.device.title"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { editorToolbar }
            }
            .accessibilityIdentifier("design.configuration.sheet")
        case .inspector:
            VStack(spacing: 0) {
                inspectorHeader
                Divider()
                configurationForm
                    .scrollContentBackground(.hidden)
                Divider()
                inspectorActions
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("design.configuration.inspector")
        case .liveInspector:
            VStack(spacing: 0) {
                inspectorHeader
                Divider()
                configurationForm
                    .scrollContentBackground(.hidden)
                    .onSubmit(onSave)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("design.configuration.inspector")
            .task(id: draft) {
                // ponytail: a 1 s pause commits, so Undo gets one step per pause, not one per inspector visit.
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, isValid else { return }
                onSave()
            }
        }
    }

    private var configurationForm: some View {
        Form {
            Section(FiliusLocalization.t("ui.945d2bcd535c")) {
                // Labeled so a filled-in field still says what it is.
                LabeledContent(FiliusLocalization.t("editor.field.name")) {
                    TextField(FiliusLocalization.t("editor.field.name"), text: $draft.displayName)
                        .textInputAutocapitalization(.words)
                        .accessibilityIdentifier("design.configuration.name")
                }
                LabeledContent(FiliusLocalization.t("ui.edcaf9aaa282"), value: nodeKindLabel)
            }

            switch node.kind {
            case .pc, .notebook:
                endpointSections
            case .router, .gateway:
                routerSections
            case .networkSwitch:
                switchSections
            case .remoteLink:
                remoteLinkSections
            case .unsupported:
                Section { Text(FiliusLocalization.t("ui.2d1053ab9ff3")) }
            }
        }
    }

    @ViewBuilder
    private var endpointSections: some View {
        Section(FiliusLocalization.t("ui.8ddcaf1cd0d5")) {
            ipv4Field(FiliusLocalization.t("editor.field.ipAddress"), text: $draft.ipAddress, identifier: "design.configuration.ip")
            ipv4Field(FiliusLocalization.t("editor.field.subnetMask"), text: $draft.subnetMask, identifier: "design.configuration.mask")
            ipv4Field(FiliusLocalization.t("editor.field.gatewayOptional"), text: $draft.defaultGateway, identifier: "design.configuration.gateway")
            ipv4Field(FiliusLocalization.t("editor.field.dnsOptional"), text: $draft.dnsServer, identifier: "design.configuration.dns")
        }
        Section(FiliusLocalization.t("hostLabel.section")) {
            Picker(FiliusLocalization.t("hostLabel.mode"), selection: $draft.hostLabelPolicy) {
                ForEach(TopologyHostLabelPolicy.allCases, id: \.self) { policy in
                    Text(FiliusLocalization.t("hostLabel.\(policy.rawValue)"))
                        .tag(policy)
                }
            }
            .accessibilityIdentifier("design.configuration.hostLabelPolicy")
            Text(FiliusLocalization.t("hostLabel.help"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        Section(FiliusLocalization.t("ui.e50d347f8eb0")) {
            Toggle(FiliusLocalization.t("ui.83d74216aac0"), isOn: $draft.wirelessEnabled)
                .accessibilityIdentifier("design.configuration.wireless.enabled")
            if draft.wirelessEnabled {
                if availableSSIDs.isEmpty {
                    Text(FiliusLocalization.t("ui.cb60e994fda6"))
                        .foregroundStyle(.secondary)
                } else {
                    Picker(FiliusLocalization.t("ui.35730746424a"), selection: $draft.wirelessSSID) {
                        ForEach(availableSSIDs, id: \.self) { ssid in
                            Text(ssid).tag(ssid)
                        }
                    }
                    .accessibilityIdentifier("design.configuration.wireless.ssid")
                }
            }
        }
    }

    @ViewBuilder
    private var routerSections: some View {
        ForEach($draft.interfaceConfigurations) { $configuration in
            Section(interfaceSectionTitle(for: configuration.id)) {
                if let detail = portDetails.first(where: { $0.id == configuration.id }) {
                    LabeledContent(FiliusLocalization.t("ui.2843ee905670"), value: draft.displayName)
                    LabeledContent(FiliusLocalization.t("ui.6237f0afe77f"), value: detail.role)
                    LabeledContent(
                        FiliusLocalization.t("ui.bae7d5be7082"),
                        value: detail.isOccupied
                            ? FiliusLocalization.t("ui.76093d1436a5")
                            : FiliusLocalization.t("ui.308e7cd094c0")
                    )
                    LabeledContent(FiliusLocalization.t("ui.5fbdf271e241"), value: detail.connectionDescription)
                        .accessibilityIdentifier("design.configuration.interface.\(configuration.id.uuidString).connection")
                }
                ipv4Field(
                    FiliusLocalization.t("editor.field.ipAddress"),
                    text: $configuration.ipAddress,
                    identifier: "design.configuration.interface.\(configuration.id.uuidString).ip"
                )
                ipv4Field(
                    FiliusLocalization.t("editor.field.subnetMask"),
                    text: $configuration.subnetMask,
                    identifier: "design.configuration.interface.\(configuration.id.uuidString).mask"
                )
            }
        }
        if node.kind == .gateway {
            Section(FiliusLocalization.t("ui.a2e94dff1252")) {
                ipv4Field(FiliusLocalization.t("editor.field.gatewayOptional"), text: $draft.defaultGateway, identifier: "design.configuration.gateway")
                ipv4Field(FiliusLocalization.t("editor.field.dnsOptional"), text: $draft.dnsServer, identifier: "design.configuration.dns")
            }
        }
    }

    @ViewBuilder
    private var switchSections: some View {
        Section(FiliusLocalization.t("ui.610c95b70c4d")) {
            LabeledContent(FiliusLocalization.t("editor.field.wlanSSID")) {
                TextField(FiliusLocalization.t("editor.field.wlanSSID"), text: $draft.switchSSID)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("design.configuration.switch.ssid")
            }
            LabeledContent(FiliusLocalization.t("editor.field.satRetentionSeconds")) {
                TextField(FiliusLocalization.t("editor.field.satRetentionSeconds"), text: $draft.switchRetentionSeconds)
                    .keyboardType(.numberPad)
                    .accessibilityIdentifier("design.configuration.switch.retentionSeconds")
            }
        }
        Section(FiliusLocalization.t("ui.10a159f4e31f")) {
            LabeledContent(FiliusLocalization.t("ui.764c4c059865"), value: "\(node.ports.count)")
            LabeledContent(FiliusLocalization.t("ui.14cb26ef5342"), value: "\(node.ports.filter { !$0.isOccupied }.count)")
        }
    }

    @ViewBuilder
    private var remoteLinkSections: some View {
        Section(FiliusLocalization.t("ui.30b8b5ee6804")) {
            Toggle(FiliusLocalization.t("ui.4f68e5cafabb"), isOn: $draft.remoteLinkEnabled)
                .disabled(isReleaseGatedLocalNetworkConfiguration)
                .accessibilityIdentifier("design.configuration.remote-link.enabled")
            if TopologyRemoteLinkLANReleaseGate.current.isEnabled {
                Picker(FiliusLocalization.t("remoteLink.transport.title"), selection: $draft.remoteLinkTransportMode) {
                    ForEach(TopologyRemoteLinkLANReleaseGate.current.selectableTransportModes, id: \.self) { mode in
                        Text(
                            FiliusLocalization.t(
                                mode == .localNetwork
                                    ? "remoteLink.transport.localNetwork"
                                    : "remoteLink.transport.inProject"
                            )
                        )
                        .tag(mode)
                    }
                }
                .accessibilityIdentifier("design.configuration.remote-link.transport")
            } else {
                LabeledContent(
                    FiliusLocalization.t("remoteLink.transport.title"),
                    value: FiliusLocalization.t(
                        draft.remoteLinkTransportMode == .localNetwork
                            ? "remoteLink.transport.localNetwork"
                            : "remoteLink.transport.inProject"
                    )
                )
                if draft.remoteLinkTransportMode == .localNetwork {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(
                            FiliusLocalization.t("remoteLink.localNetwork.releaseGate.title"),
                            systemImage: "lock.fill"
                        )
                        .foregroundStyle(.secondary)
                        Text(FiliusLocalization.t("remoteLink.localNetwork.releaseGate.detail"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("design.configuration.remote-link.local-network-release-gate.notice")
                    Button(FiliusLocalization.t("remoteLink.localNetwork.releaseGate.useInProject")) {
                        draft.remoteLinkTransportMode = .inProject
                    }
                    .accessibilityIdentifier("design.configuration.remote-link.local-network-release-gate.use-in-project")
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                LabeledContent(FiliusLocalization.t("remoteLink.linkCode")) {
                    TextField("", text: $draft.remoteLinkPairIdentifier)
                        .multilineTextAlignment(.trailing)
                        .keyboardType(.numberPad)
                        .monospacedDigit()
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityLabel(FiliusLocalization.t("remoteLink.linkCode"))
                        .accessibilityHint(FiliusLocalization.t("remoteLink.linkCode.help"))
                        .accessibilityIdentifier("design.configuration.remote-link.pair-id")
                }
                Text(FiliusLocalization.t("remoteLink.linkCode.help"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .disabled(isReleaseGatedLocalNetworkConfiguration)
            VStack(alignment: .leading, spacing: 4) {
                LabeledContent(FiliusLocalization.t("editor.field.deterministicLatency")) {
                    TextField("", text: $draft.remoteLinkLatencyMilliseconds)
                        .multilineTextAlignment(.trailing)
                        .keyboardType(.numberPad)
                        .accessibilityLabel(FiliusLocalization.t("editor.field.deterministicLatency"))
                        .accessibilityHint(FiliusLocalization.t("remoteLink.latency.help"))
                        .accessibilityIdentifier("design.configuration.remote-link.latency-ms")
                }
                Text(FiliusLocalization.t("remoteLink.latency.help"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .disabled(isReleaseGatedLocalNetworkConfiguration)
            if draft.remoteLinkTransportMode == .localNetwork {
                if TopologyRemoteLinkLANReleaseGate.current.isEnabled {
                    Picker(FiliusLocalization.t("remoteLink.role.title"), selection: $draft.remoteLinkLANRole) {
                        Text(FiliusLocalization.t("remoteLink.role.host")).tag(TopologyRemoteLinkLANRole.host)
                        Text(FiliusLocalization.t("remoteLink.role.join")).tag(TopologyRemoteLinkLANRole.join)
                    }
                    .accessibilityIdentifier("design.configuration.remote-link.lan-role")
                    if draft.remoteLinkLANRole == .host {
                        LabeledContent(FiliusLocalization.t("remoteLink.listenPort")) {
                            TextField(FiliusLocalization.t("remoteLink.listenPort"), text: $draft.remoteLinkLANPort)
                                .keyboardType(.numberPad)
                                .accessibilityIdentifier("design.configuration.remote-link.lan-port")
                        }
                    } else {
                        Picker(FiliusLocalization.t("remoteLink.discovery.title"), selection: $draft.remoteLinkLANJoinMethod) {
                            Text(FiliusLocalization.t("remoteLink.discovery.bonjour")).tag(TopologyRemoteLinkLANJoinMethod.bonjour)
                            Text(FiliusLocalization.t("remoteLink.discovery.manual")).tag(TopologyRemoteLinkLANJoinMethod.manual)
                        }
                        .accessibilityIdentifier("design.configuration.remote-link.discovery")
                        if draft.remoteLinkLANJoinMethod == .manual {
                            LabeledContent(FiliusLocalization.t("remoteLink.remoteHost")) {
                                TextField(FiliusLocalization.t("remoteLink.remoteHost"), text: $draft.remoteLinkLANRemoteHost)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .accessibilityIdentifier("design.configuration.remote-link.remote-host")
                            }
                            LabeledContent(FiliusLocalization.t("remoteLink.remotePort")) {
                                TextField(FiliusLocalization.t("remoteLink.remotePort"), text: $draft.remoteLinkLANRemotePort)
                                    .keyboardType(.numberPad)
                                    .accessibilityIdentifier("design.configuration.remote-link.remote-port")
                            }
                        }
                    }
                    Text(FiliusLocalization.t("remoteLink.localNetwork.help"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text(FiliusLocalization.t("ui.4e9c2f9ead7f"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("design.configuration.remote-link.compatibility")
            }
        }
        Section(FiliusLocalization.t("ui.0351a971d122")) {
            if let detail = portDetails.first {
                LabeledContent(FiliusLocalization.t("ui.2843ee905670"), value: draft.displayName)
                LabeledContent(FiliusLocalization.t("ui.6237f0afe77f"), value: detail.role)
                LabeledContent(
                    FiliusLocalization.t("ui.bae7d5be7082"),
                    value: detail.isOccupied
                        ? FiliusLocalization.t("ui.76093d1436a5")
                        : FiliusLocalization.t("ui.308e7cd094c0")
                )
                LabeledContent(FiliusLocalization.t("ui.5fbdf271e241"), value: detail.connectionDescription)
            }
        }
    }

    private var inspectorHeader: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(FiliusLocalization.t("inspector.device.title"))
                    .font(.headline)
                Text(draft.displayName)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Button(action: onCancel) {
                Image(systemName: "xmark")
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(FiliusLocalization.t("ui.07af7cb30fca"))
            .accessibilityIdentifier("design.configuration.close")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var inspectorActions: some View {
        HStack {
            Button(FiliusLocalization.t("ui.07af7cb30fca"), action: onCancel)
                .buttonStyle(.bordered)
            Spacer()
            Button(FiliusLocalization.t("ui.9ed6503318b5"), action: onSave)
                .buttonStyle(.borderedProminent)
                .disabled(!isValid)
                .accessibilityIdentifier("design.configuration.save")
        }
        .padding(12)
        .background(.bar)
    }

    @ToolbarContentBuilder
    private var editorToolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(FiliusLocalization.t("ui.07af7cb30fca"), action: onCancel)
        }
        ToolbarItem(placement: .confirmationAction) {
            Button(FiliusLocalization.t("ui.9ed6503318b5"), action: onSave)
                .disabled(!isValid)
                .accessibilityIdentifier("design.configuration.save")
        }
    }

    @ViewBuilder
    private func ipv4Field(_ title: String, text: Binding<String>, identifier: String) -> some View {
        LabeledContent(title) {
            TextField(title, text: text)
                .keyboardType(.numbersAndPunctuation)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focusedAddressField, equals: identifier)
                .accessibilityIdentifier(identifier)
        }
        // A long label puts the field on a second line; tapping anywhere in the row starts typing.
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded { focusedAddressField = identifier })
    }

    private var isValid: Bool {
        draft.isValid(for: node, availableSSIDs: availableSSIDs)
    }

    private var isReleaseGatedLocalNetworkConfiguration: Bool {
        draft.remoteLinkTransportMode == .localNetwork
            && !TopologyRemoteLinkLANReleaseGate.current.isEnabled
    }

    private var nodeKindLabel: String {
        switch node.kind {
        case .pc: return FiliusLocalization.t("model.pc")
        case .notebook: return FiliusLocalization.t("model.notebook")
        case .networkSwitch: return FiliusLocalization.t("model.switch")
        case .router: return FiliusLocalization.t("model.router")
        case .gateway: return FiliusLocalization.t("model.gateway")
        case .remoteLink: return FiliusLocalization.t("model.remoteLink")
        case .unsupported: return FiliusLocalization.t("model.unsupported")
        }
    }

    private func interfaceSectionTitle(for portID: UUID) -> String {
        let label = interfaceLabel(for: portID)
        guard let detail = portDetails.first(where: { $0.id == portID }) else {
            return label
        }
        return FiliusLocalization.t("editor.interface.section", detail.role, label)
    }

    private func interfaceLabel(for portID: UUID) -> String {
        guard let port = node.ports.first(where: { $0.id == portID }) else {
            return FiliusLocalization.t("editor.interface")
        }
        return FiliusLocalization.t("editor.interface.named", port.label)
    }
}

struct JavaConfigurationBackground: View {
    var body: some View {
        if let image = TopologyParityAssetLoader.load(relativePath: "allgemein/konfigPanel_hg.png") {
            Image(uiImage: image)
                .resizable(resizingMode: .tile)
        } else {
            FiliusExperienceTokens.javaPanelSurface
        }
    }
}
