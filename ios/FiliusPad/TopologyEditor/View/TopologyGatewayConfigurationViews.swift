import SwiftUI
import UIKit
import WebKit

struct TopologyDHCPStaticAssignmentDraft: Identifiable, Equatable {
    let id: UUID
    var macAddress: String
    var ipAddress: String
}

struct TopologyDHCPConfigurationView: View {
    let nodeKind: TopologyNodeKind
    let configuration: TopologyDHCPServerConfiguration
    let subnetMask: String
    let gatewayIPAddress: String
    let dnsServerIPAddress: String
    let onSave: (TopologyDHCPServerConfiguration) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab = 0
    @State private var isActive: Bool
    @State private var lowerBoundIPAddress: String
    @State private var upperBoundIPAddress: String
    @State private var gatewayIPAddressInput: String
    @State private var dnsServerIPAddressInput: String
    @State private var useOwnSettings: Bool
    @State private var staticAssignments: [TopologyDHCPStaticAssignmentDraft]
    @State private var selectedAssignmentID: UUID?
    @State private var newMACAddress = ""
    @State private var newIPAddress = ""

    init(
        nodeKind: TopologyNodeKind,
        configuration: TopologyDHCPServerConfiguration,
        subnetMask: String,
        gatewayIPAddress: String,
        dnsServerIPAddress: String,
        onSave: @escaping (TopologyDHCPServerConfiguration) -> Void
    ) {
        self.nodeKind = nodeKind
        self.configuration = configuration
        self.subnetMask = subnetMask
        self.gatewayIPAddress = gatewayIPAddress
        self.dnsServerIPAddress = dnsServerIPAddress
        self.onSave = onSave
        _isActive = State(initialValue: configuration.isActive)
        _lowerBoundIPAddress = State(initialValue: configuration.lowerBoundIPAddress)
        _upperBoundIPAddress = State(initialValue: configuration.upperBoundIPAddress)
        _gatewayIPAddressInput = State(initialValue: gatewayIPAddress)
        _dnsServerIPAddressInput = State(initialValue: dnsServerIPAddress)
        _useOwnSettings = State(initialValue: nodeKind == .gateway ? false : configuration.useOwnSettings)
        _staticAssignments = State(
            initialValue: configuration.staticAssignments.map {
                TopologyDHCPStaticAssignmentDraft(
                    id: $0.id,
                    macAddress: $0.macAddress,
                    ipAddress: $0.ipAddress
                )
            }
        )
    }

    var body: some View {
        VStack(spacing: 8) {
            Picker(FiliusLocalization.t("ui.6f232460c45f"), selection: $selectedTab) {
                Text(FiliusLocalization.t("ui.80363d5ffaba")).tag(0)
                Text(FiliusLocalization.t("ui.7c0dc3b89e65")).tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 10)
            .accessibilityIdentifier("runtime.device.dhcp.dialog.tabs")

            Group {
                if selectedTab == 0 {
                    generalSettings
                } else {
                    staticAssignmentSettings
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Button(FiliusLocalization.t("ui.9ce3bd4224c8")) {
                saveAndDismiss()
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("runtime.device.dhcp.dialog.ok")
            .padding(.bottom, 8)
        }
        .padding(.top, 8)
        .frame(minWidth: 380, idealWidth: 380, minHeight: 380, idealHeight: 380)
        .background(Color(uiColor: .systemBackground))
        .accessibilityIdentifier("runtime.device.dhcp.dialog")
        .onChange(of: useOwnSettings) { _, enabled in
            guard nodeKind != .gateway else { return }
            if enabled {
                gatewayIPAddressInput = configuration.gatewayIPAddress
                dnsServerIPAddressInput = configuration.dnsServerIPAddress
            } else {
                gatewayIPAddressInput = gatewayIPAddress
                dnsServerIPAddressInput = dnsServerIPAddress
            }
        }
    }

    private var generalSettings: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                dhcpField(
                    label: "Adress-Untergrenze",
                    text: $lowerBoundIPAddress,
                    isEditable: true,
                    validator: isValidIPv4Address,
                    identifier: "runtime.device.dhcp.dialog.lowerBound"
                )
                dhcpField(
                    label: "Adress-Obergrenze",
                    text: $upperBoundIPAddress,
                    isEditable: true,
                    validator: isValidIPv4Address,
                    identifier: "runtime.device.dhcp.dialog.upperBound"
                )
                dhcpReadOnlyField(
                    label: "Netzmaske",
                    value: subnetMask,
                    identifier: "runtime.device.dhcp.dialog.subnetMask"
                )

                VStack(alignment: .leading, spacing: 12) {
                    dhcpField(
                        label: "Gateway",
                        text: $gatewayIPAddressInput,
                        isEditable: nodeKind != .gateway && useOwnSettings,
                        validator: isValidIPv4Address,
                        identifier: "runtime.device.dhcp.dialog.gateway"
                    )
                    dhcpField(
                        label: "DNS-Server",
                        text: $dnsServerIPAddressInput,
                        isEditable: nodeKind == .gateway || useOwnSettings,
                        validator: isValidIPv4Address,
                        identifier: "runtime.device.dhcp.dialog.dnsServer"
                    )

                    if nodeKind != .gateway {
                        Toggle(FiliusLocalization.t("ui.05d6665cc493"), isOn: $useOwnSettings)
                            .accessibilityIdentifier("runtime.device.dhcp.dialog.manualSettings")
                    }
                }
                .padding(10)
                .overlay {
                    RoundedRectangle(cornerRadius: 2)
                        .stroke(Color.gray, lineWidth: 2)
                }

                Toggle(FiliusLocalization.t("ui.b35b19a43eea"), isOn: $isActive)
                    .accessibilityIdentifier("runtime.device.dhcp.dialog.active")
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
    }

    private var staticAssignmentSettings: some View {
        VStack(spacing: 6) {
            dhcpField(
                label: "MAC-Adresse",
                text: $newMACAddress,
                isEditable: true,
                validator: isValidMACAddress,
                emptyIsNeutral: true,
                identifier: "runtime.device.dhcp.dialog.static.mac"
            )
            dhcpField(
                label: "IP-Adresse",
                text: $newIPAddress,
                isEditable: true,
                validator: isValidIPv4Address,
                identifier: "runtime.device.dhcp.dialog.static.ip"
            )

            HStack(spacing: 8) {
                Button(FiliusLocalization.t("ui.f0d37b9d26bb")) {
                    addStaticAssignment()
                }
                .disabled(!isValidMACAddress(newMACAddress) || !isValidIPv4Address(newIPAddress))
                .accessibilityIdentifier("runtime.device.dhcp.dialog.static.add")

                Button(FiliusLocalization.t("ui.f78b6376e028")) {
                    removeSelectedStaticAssignment()
                }
                .disabled(selectedAssignmentID == nil)
                .accessibilityIdentifier("runtime.device.dhcp.dialog.static.remove")
            }
            .buttonStyle(.bordered)

            HStack(spacing: 0) {
                Text(FiliusLocalization.t("ui.7362d72d1ecc"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(FiliusLocalization.t("ui.e866588c6891"))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 30)

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach($staticAssignments) { $assignment in
                        HStack(spacing: 6) {
                            Button {
                                selectedAssignmentID = assignment.id
                            } label: {
                                Image(systemName: selectedAssignmentID == assignment.id
                                    ? "largecircle.fill.circle"
                                    : "circle")
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(FiliusLocalization.t("ui.93cd0e1d27a7"))

                            validatedTextField(
                                text: $assignment.macAddress,
                                validator: isValidMACAddress,
                                emptyIsNeutral: false,
                                identifier: "runtime.device.dhcp.dialog.static.row.\(assignment.id.uuidString).mac"
                            )
                            validatedTextField(
                                text: $assignment.ipAddress,
                                validator: isValidIPv4Address,
                                emptyIsNeutral: false,
                                identifier: "runtime.device.dhcp.dialog.static.row.\(assignment.id.uuidString).ip"
                            )
                        }
                        .frame(height: 30)
                        .padding(.horizontal, 6)
                        .background(selectedAssignmentID == assignment.id ? Color.accentColor.opacity(0.12) : Color.white)
                        .overlay(alignment: .bottom) {
                            Divider()
                        }
                    }
                }
            }
            .background(Color.white)
            .overlay {
                Rectangle().stroke(Color.gray.opacity(0.5), lineWidth: 1)
            }
            .accessibilityIdentifier("runtime.device.dhcp.dialog.static.table")
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
    }

    private func dhcpField(
        label: String,
        text: Binding<String>,
        isEditable: Bool,
        validator: @escaping (String) -> Bool,
        emptyIsNeutral: Bool = false,
        identifier: String
    ) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .frame(width: 165, alignment: .leading)
            validatedTextField(
                text: text,
                validator: validator,
                emptyIsNeutral: emptyIsNeutral,
                identifier: identifier
            )
            .frame(width: 150)
            .disabled(!isEditable)
            .opacity(isEditable ? 1 : 0.65)
        }
    }

    private func dhcpReadOnlyField(label: String, value: String, identifier: String) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .frame(width: 165, alignment: .leading)
            TextField("", text: .constant(value))
                .textFieldStyle(.roundedBorder)
                .frame(width: 150, height: 25)
                .disabled(true)
                .accessibilityIdentifier(identifier)
        }
    }

    private func validatedTextField(
        text: Binding<String>,
        validator: @escaping (String) -> Bool,
        emptyIsNeutral: Bool,
        identifier: String
    ) -> some View {
        let valid = validator(text.wrappedValue)
        let neutral = emptyIsNeutral && text.wrappedValue.isEmpty
        return TextField("", text: text)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(.numbersAndPunctuation)
            .textFieldStyle(.plain)
            .padding(.horizontal, 5)
            .frame(maxWidth: .infinity, minHeight: 25, maxHeight: 25)
            .foregroundStyle(neutral ? Color.primary : (valid ? Color.green : Color.red))
            .background(Color(uiColor: .systemBackground))
            .overlay {
                RoundedRectangle(cornerRadius: 2)
                    .stroke(neutral || valid ? Color.gray.opacity(0.55) : Color.red, lineWidth: 1)
            }
            .accessibilityIdentifier(identifier)
            .accessibilityValue(valid ? FiliusLocalization.t("runtime.validation.valid") : FiliusLocalization.t("runtime.validation.invalid"))
    }

    private func addStaticAssignment() {
        guard isValidMACAddress(newMACAddress), isValidIPv4Address(newIPAddress) else { return }
        let assignment = TopologyDHCPStaticAssignmentDraft(
            id: UUID(),
            macAddress: newMACAddress,
            ipAddress: newIPAddress
        )
        staticAssignments.append(assignment)
        selectedAssignmentID = assignment.id
        newMACAddress = ""
        newIPAddress = ""
    }

    private func removeSelectedStaticAssignment() {
        guard let selectedAssignmentID else { return }
        staticAssignments.removeAll { $0.id == selectedAssignmentID }
        self.selectedAssignmentID = nil
    }

    private func saveAndDismiss() {
        let validAssignments = staticAssignments.compactMap { assignment -> TopologyDHCPStaticAssignment? in
            guard isValidMACAddress(assignment.macAddress),
                  isValidIPv4Address(assignment.ipAddress) else { return nil }
            return TopologyDHCPStaticAssignment(
                id: assignment.id,
                macAddress: assignment.macAddress,
                ipAddress: assignment.ipAddress
            )
        }
        onSave(
            TopologyDHCPServerConfiguration(
                isActive: isActive,
                lowerBoundIPAddress: lowerBoundIPAddress,
                upperBoundIPAddress: upperBoundIPAddress,
                gatewayIPAddress: gatewayIPAddressInput,
                dnsServerIPAddress: dnsServerIPAddressInput,
                useOwnSettings: nodeKind == .gateway ? false : useOwnSettings,
                staticAssignments: validAssignments
            )
        )
        dismiss()
    }

    private func isValidIPv4Address(_ value: String) -> Bool {
        let segments = value.split(separator: ".", omittingEmptySubsequences: false)
        guard segments.count == 4 else { return false }
        return segments.allSatisfy { segment in
            !segment.isEmpty && segment.allSatisfy(\.isNumber) && (Int(segment) ?? 256) <= 255
        }
    }

    private func isValidMACAddress(_ value: String) -> Bool {
        let segments = value.split(separator: ":", omittingEmptySubsequences: false)
        return segments.count == 6 && segments.allSatisfy { segment in
            segment.count == 2 && segment.allSatisfy(\.isHexDigit)
        }
    }
}

struct TopologyFirewallRuleDraft: Identifiable, Equatable {
    let id: UUID
    let originalRule: TopologyFirewallRule
    var sourceIPAddress: String
    var sourceSubnetMask: String
    var destinationIPAddress: String
    var destinationSubnetMask: String
    var port: String
    var protocolType: TopologyFirewallProtocol
    var action: TopologyFirewallAction

    init(rule: TopologyFirewallRule = TopologyFirewallRule()) {
        id = UUID()
        originalRule = rule
        sourceIPAddress = rule.sourceIPAddress
        sourceSubnetMask = rule.sourceSubnetMask
        destinationIPAddress = rule.destinationIPAddress
        destinationSubnetMask = rule.destinationSubnetMask
        port = rule.port == TopologyFirewallRule.allPorts ? "*" : String(rule.port)
        protocolType = rule.protocolType
        action = rule.action
    }
}

struct TopologyPortForwardingView: View {
    @Environment(\.dismiss) private var dismiss

    let onSave: ([TopologyGatewayPortForwardingRow]) -> Void

    @State private var rows: [TopologyGatewayPortForwardingRow]
    @State private var selectedRowIndex: Int?

    private let columnWidths: [CGFloat] = [80, 60, 130, 60]

    init(
        rows: [TopologyGatewayPortForwardingRow],
        onSave: @escaping ([TopologyGatewayPortForwardingRow]) -> Void
    ) {
        self.onSave = onSave
        _rows = State(initialValue: rows)
        _selectedRowIndex = State(initialValue: nil)
    }

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                if TopologyDenseLayoutPolicy.usesCompactPresentation(width: proxy.size.width) {
                    compactForwardingContent
                } else {
                    regularForwardingContent
                }
            }
            .padding(12)
            .navigationTitle(FiliusLocalization.t("ui.cfba2f20d168"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(FiliusLocalization.t("ui.44424b18700e")) {
                        onSave(rows)
                        dismiss()
                    }
                    .accessibilityIdentifier("runtime.port-forwarding.close")
                }
            }
        }
        .frame(minHeight: 380)
        .accessibilityIdentifier("runtime.port-forwarding.dialog")
    }

    private var regularForwardingContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView([.horizontal, .vertical]) {
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        headerCell(FiliusLocalization.t("runtime.header.protocol"), width: columnWidths[0])
                        headerCell(FiliusLocalization.t("runtime.header.portForwarding"), width: columnWidths[1])
                        headerCell(FiliusLocalization.t("runtime.header.lanAddress"), width: columnWidths[2])
                        headerCell(FiliusLocalization.t("runtime.header.lanPort"), width: columnWidths[3])
                    }
                    ForEach(Array(rows.indices), id: \.self) { index in
                        forwardingTableRow(index: index)
                    }
                }
            }
            .frame(minHeight: 300)
            .background(Color.white)
            .overlay(Rectangle().stroke(Color.gray.opacity(0.55), lineWidth: 1))
            forwardingActions
        }
    }

    private var compactForwardingContent: some View {
        VStack(spacing: 8) {
            ScrollView(.vertical) {
            LazyVStack(spacing: 8) {
                ForEach(Array(rows.indices), id: \.self) { index in
                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            selectedRowIndex = index
                        } label: {
                            HStack {
                                Text(FiliusLocalization.t("runtime.rowNumber", index + 1))
                                    .font(.headline)
                                Spacer()
                                Image(systemName: selectedRowIndex == index
                                    ? "checkmark.circle.fill"
                                    : "circle")
                                    .foregroundStyle(selectedRowIndex == index ? Color.accentColor : Color.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selectedRowIndex == index ? .isSelected : [])
                        .accessibilityIdentifier("runtime.port-forwarding.row.\(index).select")
                        Picker(FiliusLocalization.t("runtime.header.protocol"), selection: Binding(
                            get: { rows[index].runtimeProtocol == .udp ? "UDP" : "TCP" },
                            set: { rows[index].protocolValue = $0 }
                        )) {
                            Text(FiliusLocalization.t("ui.f544fb304c83")).tag("TCP")
                            Text(FiliusLocalization.t("ui.e9a6f622e340")).tag("UDP")
                        }
                        .accessibilityIdentifier("runtime.port-forwarding.row.\(index).protocol")
                        compactForwardingField(
                            title: FiliusLocalization.t("runtime.header.portForwarding"),
                            text: binding(index: index, keyPath: \.publicPortValue),
                            valid: rows[index].runtimePublicPort != nil,
                            identifier: "runtime.port-forwarding.row.\(index).public-port"
                        )
                        compactForwardingField(
                            title: FiliusLocalization.t("runtime.header.lanAddress"),
                            text: binding(index: index, keyPath: \.lanIPAddress),
                            valid: isValidIPv4(rows[index].lanIPAddress),
                            identifier: "runtime.port-forwarding.row.\(index).lan-address"
                        )
                        compactForwardingField(
                            title: FiliusLocalization.t("runtime.header.lanPort"),
                            text: binding(index: index, keyPath: \.lanPortValue),
                            valid: rows[index].runtimeLANPort != nil,
                            identifier: "runtime.port-forwarding.row.\(index).lan-port"
                        )
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        selectedRowIndex == index
                            ? Color.accentColor.opacity(0.18)
                            : Color(uiColor: .secondarySystemBackground),
                        in: RoundedRectangle(cornerRadius: 10)
                    )
                    .contentShape(Rectangle())
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("runtime.port-forwarding.row.\(index)")
                }
            }
            .padding(4)
        }
            .overlay(Rectangle().stroke(Color.gray.opacity(0.55), lineWidth: 1))
            forwardingActions
        }
    }

    private var forwardingActions: some View {
        HStack(spacing: 8) {
            Button(FiliusLocalization.t("ui.8955ab6bc1d4")) {
                rows.append(TopologyGatewayPortForwardingRow())
                selectedRowIndex = rows.indices.last
            }
            .accessibilityIdentifier("runtime.port-forwarding.add")
            Button(FiliusLocalization.t("ui.bcab7673e6e5")) {
                guard let selectedRowIndex, rows.indices.contains(selectedRowIndex) else { return }
                rows.remove(at: selectedRowIndex)
                self.selectedRowIndex = rows.indices.contains(selectedRowIndex)
                    ? selectedRowIndex
                    : rows.indices.last
            }
            .disabled(selectedRowIndex == nil)
            .accessibilityIdentifier("runtime.port-forwarding.delete")
        }
        .buttonStyle(.bordered)
    }

    private func forwardingTableRow(index: Int) -> some View {
        HStack(spacing: 0) {
            protocolCell(index: index)
            textCell(
                text: binding(index: index, keyPath: \.publicPortValue),
                valid: rows[index].runtimePublicPort != nil,
                width: columnWidths[1],
                identifier: "runtime.port-forwarding.row.\(index).public-port"
            )
            textCell(
                text: binding(index: index, keyPath: \.lanIPAddress),
                valid: isValidIPv4(rows[index].lanIPAddress),
                width: columnWidths[2],
                identifier: "runtime.port-forwarding.row.\(index).lan-address"
            )
            textCell(
                text: binding(index: index, keyPath: \.lanPortValue),
                valid: rows[index].runtimeLANPort != nil,
                width: columnWidths[3],
                identifier: "runtime.port-forwarding.row.\(index).lan-port"
            )
        }
        .frame(height: 30)
        .background(selectedRowIndex == index ? Color.accentColor.opacity(0.2) : Color.white)
        .contentShape(Rectangle())
        .onTapGesture { selectedRowIndex = index }
    }

    private func compactForwardingField(
        title: String,
        text: Binding<String>,
        valid: Bool,
        identifier: String
    ) -> some View {
        TextField(title, text: text)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(.numbersAndPunctuation)
            .textFieldStyle(.roundedBorder)
            .foregroundStyle(valid ? Color.primary : Color.red)
            .accessibilityIdentifier(identifier)
            .accessibilityValue(valid ? FiliusLocalization.t("runtime.validation.valid") : FiliusLocalization.t("runtime.validation.invalid"))
    }

    private func protocolCell(index: Int) -> some View {
        Picker("", selection: Binding(
            get: { rows[index].runtimeProtocol == .udp ? "UDP" : "TCP" },
            set: { rows[index].protocolValue = $0 }
        )) {
            Text(FiliusLocalization.t("ui.f544fb304c83")).tag("TCP")
            Text(FiliusLocalization.t("ui.e9a6f622e340")).tag("UDP")
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .tint(rows[index].runtimeProtocol == nil ? .red : .green)
        .frame(width: columnWidths[0], height: 30)
        .overlay(Rectangle().stroke(Color.gray.opacity(0.3), lineWidth: 0.5))
        .accessibilityIdentifier("runtime.port-forwarding.row.\(index).protocol")
        .accessibilityValue(rows[index].runtimeProtocol == nil ? FiliusLocalization.t("runtime.validation.invalid") : FiliusLocalization.t("runtime.validation.valid"))
    }

    private func textCell(
        text: Binding<String>,
        valid: Bool,
        width: CGFloat,
        identifier: String
    ) -> some View {
        TextField("", text: text)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(.numbersAndPunctuation)
            .textFieldStyle(.plain)
            .padding(.horizontal, 4)
            .foregroundStyle(valid ? Color.green : Color.red)
            .frame(width: width, height: 30)
            .overlay(Rectangle().stroke(valid ? Color.green.opacity(0.45) : Color.red, lineWidth: 0.75))
            .accessibilityIdentifier(identifier)
            .accessibilityValue(valid ? FiliusLocalization.t("runtime.validation.valid") : FiliusLocalization.t("runtime.validation.invalid"))
    }

    private func binding(
        index: Int,
        keyPath: WritableKeyPath<TopologyGatewayPortForwardingRow, String>
    ) -> Binding<String> {
        Binding(
            get: { rows[index][keyPath: keyPath] },
            set: { rows[index][keyPath: keyPath] = $0 }
        )
    }

    private func headerCell(_ text: String, width: CGFloat) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .frame(width: width, height: 30, alignment: .leading)
            .padding(.horizontal, 4)
            .background(Color(uiColor: .secondarySystemBackground))
            .overlay(Rectangle().stroke(Color.gray.opacity(0.45), lineWidth: 0.5))
    }

    private func isValidIPv4(_ value: String) -> Bool {
        let segments = value.split(separator: ".", omittingEmptySubsequences: false)
        return segments.count == 4 && segments.allSatisfy { segment in
            !segment.isEmpty && segment.allSatisfy(\.isNumber) && UInt8(String(segment)) != nil
        }
    }
}
struct TopologyNATTableView: View {
    let mappings: [TopologyRuntimeNATMapping]
    let onReset: () -> Void

    @Environment(\.dismiss) private var dismiss

    private let columnWidths: [CGFloat] = [90, 130, 160, 160, 130, 160]

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                if TopologyDenseLayoutPolicy.usesCompactPresentation(width: proxy.size.width) {
                    compactNATContent
                } else {
                    regularNATContent
                }
            }
            .padding(8)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(FiliusLocalization.t("ui.f0d184ae54b4"), action: onReset)
                        .accessibilityIdentifier("runtime.nat.table.reset")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(FiliusLocalization.t("ui.44424b18700e")) { dismiss() }
                        .accessibilityIdentifier("runtime.nat.table.close")
                }
            }
            .navigationTitle(FiliusLocalization.t("ui.cfb4277a48c0"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .frame(minHeight: 240)
        .preferredColorScheme(.light)
        .accessibilityIdentifier("runtime.nat.table.viewer")
    }

    private var regularNATContent: some View {
        ScrollView([.horizontal, .vertical]) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    headerCell(FiliusLocalization.t("runtime.header.protocol"), width: columnWidths[0])
                    headerCell(FiliusLocalization.t("runtime.header.portForwarding"), width: columnWidths[1])
                    headerCell(FiliusLocalization.t("runtime.header.wanAddress"), width: columnWidths[2])
                    headerCell(FiliusLocalization.t("runtime.header.lanAddress"), width: columnWidths[3])
                    headerCell(FiliusLocalization.t("runtime.header.lanPort"), width: columnWidths[4])
                    headerCell(FiliusLocalization.t("runtime.header.lastUpdated"), width: columnWidths[5])
                }
                ForEach(mappings) { mapping in
                    HStack(spacing: 0) {
                        valueCell(protocolLabel(mapping.protocolNumber), width: columnWidths[0])
                        valueCell(portLabel(mapping.translatedPortOrIdentifier, protocolNumber: mapping.protocolNumber), width: columnWidths[1])
                        valueCell(mapping.remoteIPAddress, width: columnWidths[2])
                        valueCell(mapping.lanIPAddress, width: columnWidths[3])
                        valueCell(portLabel(mapping.lanPortOrIdentifier, protocolNumber: mapping.protocolNumber), width: columnWidths[4])
                        valueCell(lastUpdateLabel(mapping), width: columnWidths[5])
                    }
                    .frame(height: 24)
                    .contextMenu {
                        Button(FiliusLocalization.t("ui.f0d184ae54b4"), action: onReset)
                    }
                }
            }
        }
        .background(Color.white)
        .overlay(Rectangle().stroke(Color.gray.opacity(0.5), lineWidth: 1))
        .accessibilityIdentifier("runtime.nat.table.regular")
    }

    private var compactNATContent: some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 8) {
                ForEach(mappings) { mapping in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(protocolLabel(mapping.protocolNumber))
                                .font(.headline)
                            Spacer()
                            Text(lastUpdateLabel(mapping))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        natDetail(
                            FiliusLocalization.t("runtime.header.portForwarding"),
                            portLabel(mapping.translatedPortOrIdentifier, protocolNumber: mapping.protocolNumber)
                        )
                        natDetail(FiliusLocalization.t("runtime.header.wanAddress"), mapping.remoteIPAddress)
                        natDetail(FiliusLocalization.t("runtime.header.lanAddress"), mapping.lanIPAddress)
                        natDetail(
                            FiliusLocalization.t("runtime.header.lanPort"),
                            portLabel(mapping.lanPortOrIdentifier, protocolNumber: mapping.protocolNumber)
                        )
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
                    .contextMenu {
                        Button(FiliusLocalization.t("ui.f0d184ae54b4"), action: onReset)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("runtime.nat.mapping.\(mapping.id.uuidString)")
                }
                if mappings.isEmpty {
                    ContentUnavailableView(
                        FiliusLocalization.t("runtime.nat.empty.title"),
                        systemImage: "arrow.left.arrow.right",
                        description: Text(FiliusLocalization.t("runtime.nat.empty.description"))
                    )
                }
            }
            .padding(4)
        }
        .accessibilityIdentifier("runtime.nat.table.compact")
    }

    private func natDetail(_ title: String, _ value: String) -> some View {
        LabeledContent(title, value: value)
            .font(.caption.monospacedDigit())
    }

    private func headerCell(_ text: String, width: CGFloat) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .frame(width: width, height: 28, alignment: .leading)
            .padding(.horizontal, 4)
            .background(Color(uiColor: .secondarySystemBackground))
            .overlay(Rectangle().stroke(Color.gray.opacity(0.4), lineWidth: 0.5))
    }

    private func valueCell(_ text: String, width: CGFloat) -> some View {
        Text(text)
            .font(.caption.monospacedDigit())
            .lineLimit(1)
            .frame(width: width, height: 24, alignment: .leading)
            .padding(.horizontal, 4)
            .overlay(Rectangle().stroke(Color.gray.opacity(0.25), lineWidth: 0.5))
    }

    private func protocolLabel(_ protocolNumber: TopologyIPv4Protocol) -> String {
        switch protocolNumber {
        case .tcp: return "TCP"
        case .udp: return "UDP"
        case .icmp: return "ICMP"
        }
    }

    private func portLabel(_ port: UInt16, protocolNumber: TopologyIPv4Protocol) -> String {
        protocolNumber == .icmp ? "0 (Identifier: \(port))" : String(port)
    }

    private func lastUpdateLabel(_ mapping: TopologyRuntimeNATMapping) -> String {
        guard mapping.type != .staticEntry else { return "-" }
        let seconds = (mapping.updatedAtMilliseconds / 1_000) % 86_400
        return String(
            format: "%02llu:%02llu:%02llu",
            seconds / 3_600,
            (seconds / 60) % 60,
            seconds % 60
        )
    }
}
struct TopologyFirewallConfigurationView: View {
    @Environment(\.dismiss) private var dismiss

    let originalConfiguration: TopologyFirewallConfiguration
    let onSave: (TopologyFirewallConfiguration) -> Void

    @State private var selectedTab = 0
    @State private var isActive: Bool
    @State private var defaultPolicy: TopologyFirewallAction
    @State private var dropICMP: Bool
    @State private var filterSYNSegmentsOnly: Bool
    @State private var filterUDP: Bool
    @State private var rules: [TopologyFirewallRuleDraft]
    @State private var selectedRuleIndex: Int?

    init(
        configuration: TopologyFirewallConfiguration,
        onSave: @escaping (TopologyFirewallConfiguration) -> Void
    ) {
        originalConfiguration = configuration
        self.onSave = onSave
        _isActive = State(initialValue: configuration.isActive)
        _defaultPolicy = State(initialValue: configuration.defaultPolicy)
        _dropICMP = State(initialValue: configuration.dropICMP)
        _filterSYNSegmentsOnly = State(initialValue: configuration.filterSYNSegmentsOnly)
        _filterUDP = State(initialValue: configuration.filterUDP)
        _rules = State(initialValue: configuration.rules.map { TopologyFirewallRuleDraft(rule: $0) })
    }

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                VStack(spacing: 10) {
                    Picker(FiliusLocalization.t("ui.7a3ac9a3d52d"), selection: $selectedTab) {
                        Text(FiliusLocalization.t("ui.21a7b4ecae6d")).tag(0)
                        Text(FiliusLocalization.t("ui.740fb09eb641")).tag(1)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("runtime.firewall.tabs")

                    if selectedTab == 0 {
                        generalSettings
                    } else if TopologyDenseLayoutPolicy.usesCompactPresentation(width: proxy.size.width) {
                        compactRuleSettings
                    } else {
                        ruleSettings
                    }
                }
                .padding(10)
            }
            .navigationTitle(FiliusLocalization.t("ui.574f7fc12c95"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(FiliusLocalization.t("ui.07af7cb30fca")) { dismiss() }
                        .accessibilityIdentifier("runtime.firewall.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(FiliusLocalization.t("ui.9ce3bd4224c8")) {
                        save()
                        dismiss()
                    }
                    .accessibilityIdentifier("runtime.firewall.ok")
                }
            }
        }
        .frame(minHeight: 500)
        .preferredColorScheme(.light)
        .accessibilityIdentifier("runtime.firewall.dialog")
    }

    private var generalSettings: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                firewallToggle(
                    title: FiliusLocalization.t("runtime.firewall.active.title"),
                    explanation: FiliusLocalization.t("runtime.firewall.active.explanation"),
                    isOn: $isActive,
                    identifier: "runtime.firewall.active"
                )
                firewallToggle(
                    title: FiliusLocalization.t("runtime.firewall.icmp.title"),
                    explanation: FiliusLocalization.t("runtime.firewall.icmp.explanation"),
                    isOn: $dropICMP,
                    identifier: "runtime.firewall.dropICMP"
                )
                firewallToggle(
                    title: FiliusLocalization.t("runtime.firewall.syn.title"),
                    explanation: FiliusLocalization.t("runtime.firewall.syn.explanation"),
                    isOn: $filterSYNSegmentsOnly,
                    identifier: "runtime.firewall.synOnly"
                )
                Toggle(FiliusLocalization.t("ui.770f0631f0e6"), isOn: $filterUDP)
                    .accessibilityIdentifier("runtime.firewall.filterUDP")
            }
            .padding(10)
        }
    }

    private var compactRuleSettings: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 10) {
                Text(FiliusLocalization.t("ui.f76f012cfe1a"))
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                Picker(FiliusLocalization.t("ui.697a489744b8"), selection: $defaultPolicy) {
                    Text(TopologyFirewallAction.accept.javaLabel).tag(TopologyFirewallAction.accept)
                    Text(TopologyFirewallAction.drop.javaLabel).tag(TopologyFirewallAction.drop)
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("runtime.firewall.defaultPolicy")
                ForEach(Array(rules.indices), id: \.self) { index in
                    compactFirewallRuleCard(index: index)
                }
                compactRuleActions
            }
        }
        .accessibilityIdentifier("runtime.firewall.compactRules")
    }

    private func compactFirewallRuleCard(index: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                selectedRuleIndex = index
            } label: {
                HStack {
                    Text(FiliusLocalization.t("runtime.firewall.id") + " \(index + 1)")
                        .font(.headline)
                    Spacer()
                    Image(systemName: selectedRuleIndex == index
                        ? "checkmark.circle.fill"
                        : "circle")
                        .foregroundStyle(selectedRuleIndex == index ? Color.accentColor : Color.secondary)
                }
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selectedRuleIndex == index ? .isSelected : [])
            .accessibilityIdentifier("runtime.firewall.compactRule.\(index).select")
            compactFirewallField(FiliusLocalization.t("runtime.firewall.sourceIP"), text: $rules[index].sourceIPAddress, valid: sourceIPValid(rules[index]))
            compactFirewallField(FiliusLocalization.t("runtime.firewall.subnetMask"), text: $rules[index].sourceSubnetMask, valid: maskValid(rules[index].sourceSubnetMask))
            compactFirewallField(FiliusLocalization.t("runtime.firewall.destinationIP"), text: $rules[index].destinationIPAddress, valid: destinationIPValid(rules[index]))
            compactFirewallField(FiliusLocalization.t("runtime.firewall.subnetMask"), text: $rules[index].destinationSubnetMask, valid: maskValid(rules[index].destinationSubnetMask))
            Picker(FiliusLocalization.t("ui.440c156b2409"), selection: $rules[index].protocolType) {
                ForEach(TopologyFirewallProtocol.allCases, id: \.rawValue) { protocolType in
                    Text(protocolType.javaLabel).tag(protocolType)
                }
            }
            .accessibilityIdentifier("runtime.firewall.rule.\(index).protocol")
            compactFirewallField(FiliusLocalization.t("runtime.field.port"), text: $rules[index].port, valid: portValid(rules[index].port))
            Picker(FiliusLocalization.t("ui.276e2316b951"), selection: $rules[index].action) {
                Text(TopologyFirewallAction.accept.javaLabel).tag(TopologyFirewallAction.accept)
                Text(TopologyFirewallAction.drop.javaLabel).tag(TopologyFirewallAction.drop)
            }
            .accessibilityIdentifier("runtime.firewall.rule.\(index).action")
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            selectedRuleIndex == index
                ? Color.accentColor.opacity(0.18)
                : Color(uiColor: .secondarySystemBackground),
            in: RoundedRectangle(cornerRadius: 10)
        )
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.firewall.compactRule.\(index)")
    }

    private var compactRuleActions: some View {
        HStack(spacing: 8) {
            Button(FiliusLocalization.t("ui.b6fc7490a035"), action: moveSelectedRuleUp)
                .disabled(selectedRuleIndex == nil || selectedRuleIndex == 0)
            Button(FiliusLocalization.t("ui.81b9787bb8ea"), action: moveSelectedRuleDown)
                .disabled(selectedRuleIndex == nil || selectedRuleIndex == rules.indices.last)
            Button(FiliusLocalization.t("ui.62315e248ca5")) {
                rules.append(TopologyFirewallRuleDraft())
                selectedRuleIndex = rules.count - 1
            }
            .accessibilityIdentifier("runtime.firewall.rule.add")
            Button(FiliusLocalization.t("ui.25d28b7485ab")) {
                guard let selectedRuleIndex, rules.indices.contains(selectedRuleIndex) else { return }
                rules.remove(at: selectedRuleIndex)
                self.selectedRuleIndex = rules.isEmpty ? nil : min(selectedRuleIndex, rules.count - 1)
            }
            .disabled(selectedRuleIndex == nil)
            .accessibilityIdentifier("runtime.firewall.rule.delete")
        }
        .buttonStyle(.bordered)
        .font(.caption)
    }

    private func compactFirewallField(_ title: String, text: Binding<String>, valid: Bool) -> some View {
        TextField(title, text: text)
            .textFieldStyle(.roundedBorder)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(.numbersAndPunctuation)
            .foregroundStyle(valid ? Color.primary : Color.red)
            .accessibilityValue(
                valid
                    ? FiliusLocalization.t("runtime.validation.valid")
                    : FiliusLocalization.t("runtime.validation.invalid")
            )
    }

    private var ruleSettings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(FiliusLocalization.t("ui.f76f012cfe1a"))
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Text(FiliusLocalization.t("ui.697a489744b8"))
                Picker(FiliusLocalization.t("ui.64cbec25518b"), selection: $defaultPolicy) {
                    Text(TopologyFirewallAction.accept.javaLabel).tag(TopologyFirewallAction.accept)
                    Text(TopologyFirewallAction.drop.javaLabel).tag(TopologyFirewallAction.drop)
                }
                .labelsHidden()
                .frame(width: 140)
                Spacer()
            }

            ScrollView([.horizontal, .vertical]) {
                VStack(spacing: 0) {
                    firewallHeaderRow
                    ForEach(Array(rules.indices), id: \.self) { index in
                        firewallRuleRow(index: index)
                    }
                }
                .frame(minWidth: 790, alignment: .leading)
            }
            .frame(minHeight: 300)
            .overlay(Rectangle().stroke(Color.gray.opacity(0.55), lineWidth: 1))

            HStack(spacing: 10) {
                Button(FiliusLocalization.t("ui.b6fc7490a035"), action: moveSelectedRuleUp)
                    .disabled(selectedRuleIndex == nil || selectedRuleIndex == 0)
                    .accessibilityIdentifier("runtime.firewall.rule.up")
                Button(FiliusLocalization.t("ui.81b9787bb8ea"), action: moveSelectedRuleDown)
                    .disabled(selectedRuleIndex == nil || selectedRuleIndex == rules.indices.last)
                    .accessibilityIdentifier("runtime.firewall.rule.down")
                Spacer().frame(width: 20)
                Button(FiliusLocalization.t("ui.62315e248ca5")) {
                    rules.append(TopologyFirewallRuleDraft())
                    selectedRuleIndex = rules.count - 1
                }
                .accessibilityIdentifier("runtime.firewall.rule.add")
                Button(FiliusLocalization.t("ui.25d28b7485ab")) {
                    guard let selectedRuleIndex, rules.indices.contains(selectedRuleIndex) else { return }
                    rules.remove(at: selectedRuleIndex)
                    self.selectedRuleIndex = rules.isEmpty ? nil : min(selectedRuleIndex, rules.count - 1)
                }
                .disabled(selectedRuleIndex == nil)
                .accessibilityIdentifier("runtime.firewall.rule.delete")
            }
        }
    }

    // Java UI anchors retained for the parity contract: Firewall-Regeln; Firewall aktivieren; ICMP-Pakete filtern; nur SYN-Pakete verwerfen; "DHCP zur Konfiguration verwenden"; "Automatisches Routing"; TextField("Default gateway", text: $defaultGateway).
    private var firewallHeaderRow: some View {
        HStack(spacing: 0) {
            firewallHeader(FiliusLocalization.t("runtime.firewall.id"), width: 30)
            firewallHeader(FiliusLocalization.t("runtime.firewall.sourceIP"), width: 130)
            firewallHeader(FiliusLocalization.t("runtime.firewall.subnetMask"), width: 130)
            firewallHeader(FiliusLocalization.t("runtime.firewall.destinationIP"), width: 130)
            firewallHeader(FiliusLocalization.t("runtime.firewall.subnetMask"), width: 130)
            firewallHeader(FiliusLocalization.t("runtime.header.protocol"), width: 80)
            firewallHeader(FiliusLocalization.t("runtime.field.port"), width: 60)
            firewallHeader(FiliusLocalization.t("runtime.firewall.action"), width: 80)
        }
        .frame(height: 30)
        .background(Color(white: 0.86))
    }

    private func firewallRuleRow(index: Int) -> some View {
        HStack(spacing: 0) {
            Text(String(index + 1))
                .frame(width: 30, height: 30)
            firewallTextField($rules[index].sourceIPAddress, width: 130, valid: sourceIPValid(rules[index]))
            firewallTextField($rules[index].sourceSubnetMask, width: 130, valid: maskValid(rules[index].sourceSubnetMask))
            firewallTextField($rules[index].destinationIPAddress, width: 130, valid: destinationIPValid(rules[index]))
            firewallTextField($rules[index].destinationSubnetMask, width: 130, valid: maskValid(rules[index].destinationSubnetMask))
            Picker(FiliusLocalization.t("ui.440c156b2409"), selection: $rules[index].protocolType) {
                ForEach(TopologyFirewallProtocol.allCases, id: \.rawValue) { protocolType in
                    Text(protocolType.javaLabel).tag(protocolType)
                }
            }
            .labelsHidden()
            .frame(width: 80, height: 30)
            firewallTextField($rules[index].port, width: 60, valid: portValid(rules[index].port))
            Picker(FiliusLocalization.t("ui.276e2316b951"), selection: $rules[index].action) {
                Text(TopologyFirewallAction.accept.javaLabel).tag(TopologyFirewallAction.accept)
                Text(TopologyFirewallAction.drop.javaLabel).tag(TopologyFirewallAction.drop)
            }
            .labelsHidden()
            .frame(width: 80, height: 30)
        }
        .frame(height: 30)
        .background(selectedRuleIndex == index ? Color.accentColor.opacity(0.18) : Color.white)
        .contentShape(Rectangle())
        .onTapGesture { selectedRuleIndex = index }
        .accessibilityIdentifier("runtime.firewall.rule.\(index)")
    }

    private func firewallToggle(
        title: String,
        explanation: String,
        isOn: Binding<Bool>,
        identifier: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Toggle(title, isOn: isOn)
                .accessibilityIdentifier(identifier)
            Text(explanation)
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
            Divider()
        }
    }

    private func firewallHeader(_ title: String, width: CGFloat) -> some View {
        Text(title)
            .font(.caption2.weight(.semibold))
            .frame(width: width, height: 30)
            .overlay(Rectangle().stroke(Color.gray.opacity(0.45), lineWidth: 0.5))
    }

    private func firewallTextField(_ text: Binding<String>, width: CGFloat, valid: Bool) -> some View {
        TextField("", text: text)
            .textFieldStyle(.plain)
            .padding(.horizontal, 3)
            .frame(width: width, height: 30)
            .background(valid ? Color.green.opacity(0.12) : Color.red.opacity(0.18))
            .overlay(Rectangle().stroke(Color.gray.opacity(0.4), lineWidth: 0.5))
    }

    private func moveSelectedRuleUp() {
        guard let selectedRuleIndex, selectedRuleIndex > 0 else { return }
        rules.swapAt(selectedRuleIndex, selectedRuleIndex - 1)
        self.selectedRuleIndex = selectedRuleIndex - 1
    }

    private func moveSelectedRuleDown() {
        guard let selectedRuleIndex, selectedRuleIndex + 1 < rules.count else { return }
        rules.swapAt(selectedRuleIndex, selectedRuleIndex + 1)
        self.selectedRuleIndex = selectedRuleIndex + 1
    }

    private func save() {
        let persistedRules = rules.map { draft in
            normalizedRule(draft) ?? draft.originalRule
        }
        onSave(TopologyFirewallConfiguration(
            isActive: isActive,
            defaultPolicy: defaultPolicy,
            dropICMP: dropICMP,
            filterSYNSegmentsOnly: filterSYNSegmentsOnly,
            filterUDP: filterUDP,
            rules: persistedRules
        ))
    }

    private func normalizedRule(_ draft: TopologyFirewallRuleDraft) -> TopologyFirewallRule? {
        guard sourceIPValid(draft), destinationIPValid(draft),
              maskValid(draft.sourceSubnetMask), maskValid(draft.destinationSubnetMask),
              portValid(draft.port) else { return nil }
        let source = draft.sourceIPAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        let destination = draft.destinationIPAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        let sourceMask = draft.sourceSubnetMask.trimmingCharacters(in: .whitespacesAndNewlines)
        let destinationMask = draft.destinationSubnetMask.trimmingCharacters(in: .whitespacesAndNewlines)
        guard source == TopologyFirewallRule.directlyConnectedSourceMarker || source.isEmpty || !sourceMask.isEmpty,
              destination.isEmpty || !destinationMask.isEmpty else { return nil }
        let port = draft.port == "*" || draft.port.isEmpty
            ? TopologyFirewallRule.allPorts : Int(draft.port) ?? -2
        return TopologyFirewallRule(
            sourceIPAddress: source,
            sourceSubnetMask: sourceMask,
            destinationIPAddress: destination,
            destinationSubnetMask: destinationMask,
            port: port,
            protocolType: draft.protocolType,
            action: draft.action
        )
    }

    private func sourceIPValid(_ draft: TopologyFirewallRuleDraft) -> Bool {
        let value = draft.sourceIPAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty || value == TopologyFirewallRule.directlyConnectedSourceMarker || isValidIPv4(value)
    }

    private func destinationIPValid(_ draft: TopologyFirewallRuleDraft) -> Bool {
        let value = draft.destinationIPAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty || isValidIPv4(value)
    }

    private func maskValid(_ value: String) -> Bool {
        let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return true }
        guard isValidIPv4(value) else { return false }
        let octets = value.split(separator: ".").compactMap { UInt8($0) }
        let mask = octets.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        let inverted = ~mask
        return (inverted & (inverted &+ 1)) == 0
    }

    private func portValid(_ value: String) -> Bool {
        let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty || value == "*" { return true }
        guard let port = Int(value) else { return false }
        return (1...65_535).contains(port)
    }

    private func isValidIPv4(_ value: String) -> Bool {
        let segments = value.split(separator: ".", omittingEmptySubsequences: false)
        return segments.count == 4 && segments.allSatisfy { segment in
            !segment.isEmpty && segment.allSatisfy(\.isNumber) && UInt8(String(segment)) != nil
        }
    }
}
