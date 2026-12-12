import SwiftUI
import UIKit
import WebKit

extension TopologyRuntimeDeviceSheet {
    var dhcpControlsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(
                FiliusLocalization.t("runtime.dhcp.useForConfiguration"),
                isOn: Binding(get: { dhcpClientConfiguration.isEnabled }, set: onSetDHCPClientEnabled)
            )
            .accessibilityIdentifier("runtime.device.dhcp.clientEnabled")

            Button(FiliusLocalization.t("ui.713eb4ed21ce")) {
                isDHCPConfigurationPresented = true
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("runtime.device.dhcp.configureServer")
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityIdentifier("runtime.device.dhcp.controls")
    }

    var dhcpServerSubnetMask: String {
        if nodeKind == .gateway {
            return interfaceConfigurations.indices.contains(1)
                ? interfaceConfigurations[1].configuration?.subnetMask ?? "255.255.255.0"
                : "255.255.255.0"
        }
        return configuration?.subnetMask ?? "255.255.255.0"
    }

    var dhcpServerGatewayIPAddress: String {
        if nodeKind == .gateway {
            return interfaceConfigurations.indices.contains(1)
                ? interfaceConfigurations[1].configuration?.ipAddress ?? "0.0.0.0"
                : "0.0.0.0"
        }
        return dhcpServerConfiguration.gatewayIPAddress
    }

    var dhcpServerDNSServerIPAddress: String {
        if nodeKind == .gateway {
            return dhcpServerConfiguration.dnsServerIPAddress
        }
        if dhcpServerConfiguration.useOwnSettings {
            return dhcpServerConfiguration.dnsServerIPAddress
        }
        return configuration?.dnsServer ?? "0.0.0.0"
    }

    var switchRetentionSeconds: UInt64 {
        (switchConfiguration?.retentionTimeMilliseconds
            ?? TopologySwitchConfiguration.defaultRetentionTimeMilliseconds) / 1_000
    }

    var switchInfoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(FiliusLocalization.t("ui.ed75426612fb"))
                .font(.subheadline.weight(.semibold))

            LabeledContent(FiliusLocalization.t("ui.a5eb8edab8ed"), value: switchConfiguration?.ssid ?? "-")
                .accessibilityIdentifier("runtime.device.switch.ssid")
            LabeledContent(FiliusLocalization.t("ui.94385a434bfa"), value: FiliusLocalization.t("runtime.seconds", switchRetentionSeconds))
            .accessibilityIdentifier("runtime.device.switch.retention")

            Divider()

            HStack {
                Text(FiliusLocalization.t("ui.c304503bacaf"))
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button(FiliusLocalization.t("ui.e305b8c66ec3"), action: onClearSwitchSAT)
                    .buttonStyle(.bordered)
                    .disabled(switchSATEntries.isEmpty)
                    .accessibilityIdentifier("runtime.device.switch.sat.clear")
            }

            if switchSATEntries.isEmpty {
                Text(FiliusLocalization.t("ui.5b5f2c96201d"))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("runtime.device.switch.sat.empty")
            } else {
                ForEach(switchSATEntries) { entry in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.macAddress)
                            .font(.caption.monospaced().weight(.semibold))
                        HStack {
                            Text(FiliusLocalization.t("runtime.port", entry.portLabel))
                            Spacer()
                            Text(FiliusLocalization.t("runtime.sat.age", String(entry.ageMilliseconds / 1_000)))
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .accessibilityIdentifier("runtime.device.switch.sat.entry.\(entry.macAddress)")
                }
            }

            Text(FiliusLocalization.t("ui.5eda88b74509"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("runtime.device.switch.info")
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    func infrastructureConfigurationSection(
        title: String,
        detail: String,
        identifierPrefix: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.subheadline.weight(.semibold))

            ForEach(interfaceConfigurations) { item in
                RuntimeInterfaceConfigurationRow(
                    item: item,
                    identifierPrefix: identifierPrefix,
                    onSave: { ipAddress, subnetMask in
                        onSaveInterfaceConfiguration(item.id, ipAddress, subnetMask)
                    }
                )
            }

            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("\(identifierPrefix).info")
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("\(identifierPrefix).configuration")
    }

    var unsupportedInfoSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(FiliusLocalization.t("ui.265856ba1562"))
                .font(.subheadline.weight(.semibold))
            Text(FiliusLocalization.t("ui.53f973064fae"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    var desktopCommandHintSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(FiliusLocalization.t("ui.a1f52cdcb3f2"))
                .font(.subheadline.weight(.semibold))

            if hasCommandPromptInstalled {
                Text(FiliusLocalization.t("ui.b86c2d4b2678"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("runtime.device.command.desktopHint")
            } else {
                Text(FiliusLocalization.t("ui.7bb2260523d6"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("runtime.device.command.locked")
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(0.28), lineWidth: 1)
        }
    }

    var commandSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(FiliusLocalization.t("ui.08e4da4e4f3b"))
                .font(.subheadline.weight(.semibold))

            TextField(FiliusLocalization.t("runtime.field.commandPrompt"), text: $command)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("runtime.device.command")

            VStack(alignment: .leading, spacing: 4) {
                Text(TopologyRuntimeCommandCatalog.helpSummary)
                Text(TopologyRuntimeCommandCatalog.substitutionBoundarySummary)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(TopologyRuntimeCommandCatalog.helpSummary) \(TopologyRuntimeCommandCatalog.substitutionBoundarySummary)")
            .accessibilityIdentifier("runtime.device.command.help")

            Button(FiliusLocalization.t("ui.6ea36ce8d494")) {
                onExecuteCommand(command)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("runtime.device.execute")
        }
    }

    var consoleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(FiliusLocalization.t("ui.9f3341d3710b"))
                .font(.subheadline.weight(.semibold))

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    if consoleEntries.isEmpty {
                        Text(FiliusLocalization.t("ui.8baa8ea3e7b9"))
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("runtime.device.console.empty")
                    } else {
                        ForEach(Array(consoleEntries.enumerated()), id: \.offset) { index, line in
                            Text(line)
                                .font(.caption.monospaced())
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityIdentifier("runtime.device.console.line.\(index)")
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 120, maxHeight: 220)
            .accessibilityIdentifier("runtime.device.console.list")
        }
    }
}
