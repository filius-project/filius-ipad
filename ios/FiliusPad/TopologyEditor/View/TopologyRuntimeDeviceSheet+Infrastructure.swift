import SwiftUI
import UIKit
import WebKit

extension TopologyRuntimeDeviceSheet {
    var remoteLinkInfoSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(FiliusLocalization.t("ui.30b8b5ee6804"))
                .font(.headline)

            LabeledContent(
                FiliusLocalization.t("ui.bae7d5be7082"),
                value: remoteLinkStatusDescription
            )
            .accessibilityIdentifier("runtime.device.remote-link.status")

            if let configuration = remoteLinkConfiguration {
                LabeledContent(
                    FiliusLocalization.t("runtime.remote.transport"),
                    value: configuration.transportMode == .localNetwork
                        ? FiliusLocalization.t("remoteLink.transport.localNetwork")
                        : FiliusLocalization.t("remoteLink.transport.inProject")
                )
                if configuration.transportMode == .localNetwork {
                    LabeledContent(
                        FiliusLocalization.t("runtime.remote.role"),
                        value: configuration.lanRole == .host
                            ? FiliusLocalization.t("remoteLink.role.host")
                            : FiliusLocalization.t("remoteLink.role.join")
                    )
                }
            }

            LabeledContent(
                FiliusLocalization.t("editor.field.pairID"),
                value: remoteLinkConfiguration?.pairIdentifier.ifEmpty("—") ?? "—"
            )
            .accessibilityIdentifier("runtime.device.remote-link.pair-id")

            LabeledContent(
                FiliusLocalization.t("runtime.remote.deterministicLatency"),
                value: remoteLinkConfiguration.map { FiliusLocalization.t("runtime.milliseconds", $0.latencyMilliseconds) } ?? "—"
            )
            .accessibilityIdentifier("runtime.device.remote-link.latency-ms")

            LabeledContent(
                FiliusLocalization.t("runtime.remote.partner"),
                value: remoteLinkPartnerDescription
            )
            .accessibilityIdentifier("runtime.device.remote-link.peer")

            LabeledContent(
                FiliusLocalization.t("runtime.remote.localPort"),
                value: remoteLinkStatus?.isLocalPortAttached == true
                    ? FiliusLocalization.t("runtime.remote.connected")
                    : FiliusLocalization.t("runtime.remote.notConnected")
            )
            .accessibilityIdentifier("runtime.device.remote-link.local-port")

            Text(FiliusLocalization.t("ui.6440aa7db31b"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("runtime.device.remote-link.compatibility")

            Button(FiliusLocalization.t("ui.9ee985560b45")) {
                isPacketExchangePresented = true
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("runtime.device.remote-link.packet-exchange.show")

            Text(FiliusLocalization.t("runtime.packetRows", packetMessageRows.count))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("runtime.device.remote-link.packet-count")
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.device.remote-link")
    }

    var remoteLinkStatusDescription: String {
        guard let condition = remoteLinkStatus?.condition else {
            return remoteLinkConfiguration?.isEnabled == true ? FiliusLocalization.t("runtime.remote.waitSimulation") : FiliusLocalization.t("runtime.remote.disabled")
        }
        switch condition {
        case .stopped:
            return FiliusLocalization.t("runtime.remote.stopped")
        case .missingConfiguration:
            return FiliusLocalization.t("runtime.remote.missingConfig")
        case .disabled:
            return FiliusLocalization.t("runtime.remote.disabled")
        case .unpaired:
            return FiliusLocalization.t("runtime.remote.waitPartner")
        case let .ambiguous(enabledNodeCount):
            return FiliusLocalization.t("runtime.remote.ambiguous", enabledNodeCount)
        case .detached, .detachedLAN:
            return FiliusLocalization.t("runtime.remote.detached")
        case .waitingForPeer:
            return FiliusLocalization.t("runtime.remote.waitPartner")
        case .connecting:
            return FiliusLocalization.t("runtime.remote.connecting")
        case let .connectionFailed(message):
            return FiliusLocalization.t("runtime.remote.failed", message)
        case .active, .activeLAN:
            return FiliusLocalization.t("runtime.remote.active")
        }
    }

    var remoteLinkPartnerDescription: String {
        guard let condition = remoteLinkStatus?.condition else { return FiliusLocalization.t("runtime.remote.noPartner") }
        switch condition {
        case let .active(partnerNodeID), let .detached(partnerNodeID):
            return partnerNodeID.uuidString
        case let .activeLAN(peerName):
            return peerName
        default:
            break
        }
        return FiliusLocalization.t("runtime.remote.noPartner")
    }

    var hasCommandPromptInstalled: Bool {
        installedPrograms.contains(.commandPrompt)
    }

    var openedRuntimeProgram: TopologyRuntimeInstallableProgram? {
        guard let activeProgram,
              installedPrograms.contains(activeProgram)
        else {
            return nil
        }

        return activeProgram
    }

    var openedProtocolApplication: TopologyProtocolApplicationDefinition? {
        guard protocolApplicationsEnabled,
              activeProgram == nil,
              let activeProtocolApplicationID,
              installedProtocolApplicationIDs.contains(activeProtocolApplicationID) else { return nil }
        return protocolApplicationDefinitions.first { $0.id == activeProtocolApplicationID }
    }

    var runtimeWorkspaceDestination: RuntimeWorkspaceDestination {
        if let openedRuntimeProgram {
            return .runtimeProgram(openedRuntimeProgram)
        }
        if let openedProtocolApplication {
            return .protocolApplication(openedProtocolApplication)
        }
        if installerExpanded {
            return .softwareManager
        }
        return .desktop
    }

    var isDesktopRuntimeNode: Bool {
        nodeKind == .pc || nodeKind == .notebook
    }

    @ViewBuilder
    var runtimeInfrastructureContent: some View {
        switch nodeKind {
        case .pc, .notebook:
            EmptyView()

        case .networkSwitch:
            switchInfoSection

        case .router:
            infrastructureConfigurationSection(
                title: FiliusLocalization.t("runtime.router.configuration.title"),
                detail: FiliusLocalization.t("runtime.router.configuration.detail"),
                identifierPrefix: "runtime.device.router"
            )

            Toggle(
                FiliusLocalization.t("runtime.router.automaticRouting"),
                isOn: Binding(get: { ripEnabled }, set: onSetRIPEnabled)
            )
            .accessibilityIdentifier("runtime.device.router.ripEnabled")

            TopologyJavaRouteTableView(
                interfaces: interfaceConfigurations,
                manualRoutes: manualRoutes,
                defaultGateway: configuration?.defaultGateway,
                onSaveManualRoutes: onSaveManualRoutes
            )
            .disabled(ripEnabled)

            Button(FiliusLocalization.t("ui.7a49d1c1b2fb")) {
                isFirewallConfigurationPresented = true
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("runtime.device.router.firewall.configure")

            webAdministrationControlsSection

        case .gateway:
            infrastructureConfigurationSection(
                title: FiliusLocalization.t("runtime.gateway.configuration.title"),
                detail: FiliusLocalization.t("runtime.gateway.configuration.detail"),
                identifierPrefix: "runtime.device.gateway"
            )

            dhcpControlsSection

            HStack(spacing: 10) {
                Button(FiliusLocalization.t("ui.7a49d1c1b2fb")) {
                    isFirewallConfigurationPresented = true
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("runtime.device.gateway.firewall.configure")

                Button(FiliusLocalization.t("ui.a050267328c5")) {
                    isNATTablePresented = true
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("runtime.device.gateway.nat.show")

                Button(FiliusLocalization.t("ui.cfba2f20d168")) {
                    isPortForwardingPresented = true
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("runtime.device.gateway.port-forwarding.configure")
            }

            webAdministrationControlsSection

        case .remoteLink:
            remoteLinkInfoSection

        case .unsupported:
            unsupportedInfoSection
        }
    }

    var webAdministrationControlsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(FiliusLocalization.t("runtime.webAdministration.title"))
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("runtime.device.web-administration.title")
            Text(FiliusLocalization.t("runtime.webAdministration.detail"))
                .font(.caption)
                .foregroundStyle(.secondary)

            Toggle(
                FiliusLocalization.t("runtime.webAdministration.enabled"),
                isOn: $adminEnabled
            )
            .accessibilityIdentifier("runtime.device.web-administration.enabled")

            TextField(FiliusLocalization.t("runtime.webAdministration.port"), text: $adminPort)
                .keyboardType(.numberPad)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("runtime.device.web-administration.port")
            TextField(FiliusLocalization.t("runtime.webAdministration.sourceNetwork"), text: $adminNetworkAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("runtime.device.web-administration.network")
            TextField(FiliusLocalization.t("runtime.webAdministration.sourceSubnetMask"), text: $adminSubnetMask)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("runtime.device.web-administration.mask")

            Button(FiliusLocalization.t("runtime.webAdministration.addNetwork")) {
                addWebAdministrationNetwork()
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("runtime.device.web-administration.add-network")

            if adminAllowedNetworks.isEmpty {
                Text(FiliusLocalization.t("runtime.webAdministration.noNetworks"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("runtime.device.web-administration.networks.empty")
            } else {
                ForEach(adminAllowedNetworks, id: \.self) { network in
                    HStack(spacing: 8) {
                        Text("\(network.networkAddress) / \(network.subnetMask)")
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                        Spacer()
                        Button(role: .destructive) {
                            removeWebAdministrationNetwork(network)
                        } label: {
                            Label(
                                FiliusLocalization.t("runtime.webAdministration.removeNetwork"),
                                systemImage: "trash"
                            )
                            .labelStyle(.iconOnly)
                        }
                        .accessibilityLabel(FiliusLocalization.t("runtime.webAdministration.removeNetwork"))
                        .accessibilityIdentifier("runtime.device.web-administration.remove-network.\(network.networkAddress).\(network.subnetMask)")
                    }
                }
            }

            HStack(spacing: 8) {
                Button(FiliusLocalization.t("runtime.webAdministration.save")) {
                    _ = saveWebAdministrationPolicy()
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("runtime.device.web-administration.save")

                Button(
                    webAdministrationRunning
                        ? FiliusLocalization.t("runtime.webAdministration.stop")
                        : FiliusLocalization.t("runtime.webAdministration.start")
                ) {
                    if webAdministrationRunning {
                        onWebAdministrationStop()
                    } else if !adminEnabled {
                        adminConfigurationError = FiliusLocalization.t("runtime.webAdministration.enableRequired")
                    } else if saveWebAdministrationPolicy() {
                        onWebAdministrationStart(adminPort)
                    }
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("runtime.device.web-administration.toggle")
            }

            Text(
                FiliusLocalization.t(
                    "runtime.webAdministration.status",
                    webAdministrationRunning
                        ? FiliusLocalization.t("runtime.status.running")
                        : FiliusLocalization.t("runtime.status.stopped")
                )
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("runtime.device.web-administration.status")

            if let adminConfigurationError {
                Text(adminConfigurationError)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("runtime.device.web-administration.error")
            }
        }
        .padding(10)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.device.web-administration")
    }

    @discardableResult
    func saveWebAdministrationPolicy() -> Bool {
        guard !adminEnabled || !adminAllowedNetworks.isEmpty else {
            adminConfigurationError = FiliusLocalization.t("runtime.webAdministration.networkRequired")
            return false
        }
        guard let port = Int(adminPort.trimmingCharacters(in: .whitespacesAndNewlines)),
              (1...65_535).contains(port)
        else {
            adminConfigurationError = FiliusLocalization.t("runtime.webAdministration.invalidPort")
            return false
        }
        adminPort = String(port)
        adminConfigurationError = nil
        onSaveWebAdministrationConfiguration(
            TopologyRuntimeWebAdministrationConfiguration(
                port: port,
                accessPolicy: TopologyRuntimeWebAdministrationAccessPolicy(
                    isEnabled: adminEnabled,
                    allowedSourceNetworks: adminAllowedNetworks
                )
            )
        )
        return true
    }

    func addWebAdministrationNetwork() {
        let networkText = adminNetworkAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        let maskText = adminSubnetMask.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let network = try? TopologyRuntimeWebAdministrationIPv4Network(
            networkAddress: networkText,
            subnetMask: maskText
        ) else {
            adminConfigurationError = FiliusLocalization.t("runtime.webAdministration.invalidNetwork")
            return
        }
        adminAllowedNetworks = TopologyRuntimeWebAdministrationAccessPolicy(
            isEnabled: adminEnabled,
            allowedSourceNetworks: adminAllowedNetworks + [network]
        ).allowedSourceNetworks
        adminNetworkAddress = ""
        adminConfigurationError = nil
    }

    func removeWebAdministrationNetwork(
        _ network: TopologyRuntimeWebAdministrationIPv4Network
    ) {
        adminAllowedNetworks.removeAll { $0 == network }
        if adminEnabled && adminAllowedNetworks.isEmpty {
            adminConfigurationError = FiliusLocalization.t("runtime.webAdministration.networkRequired")
        } else {
            adminConfigurationError = nil
        }
    }
}
