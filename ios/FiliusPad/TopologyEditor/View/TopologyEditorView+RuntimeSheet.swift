import SwiftUI
import UIKit
import UniformTypeIdentifiers

extension TopologyEditorView {
    @ViewBuilder
    func runtimeDeviceSheet(for nodeID: UUID) -> some View {
        let node = state.graph.node(withID: nodeID)

        TopologyRuntimeDeviceSheet(
            nodeID: nodeID,
            nodeKind: node?.kind ?? .unsupported,
            configuration: state.runtimeDeviceConfigurations[nodeID],
            interfaceConfigurations: node?.ports.map { port in
                TopologyRuntimeInterfaceConfigurationItem(
                    id: port.id,
                    label: port.label,
                    configuration: state.runtimeInterfaceConfigurations[
                        TopologyRuntimeInterfaceKey(nodeID: nodeID, portID: port.id)
                    ]
                )
            } ?? [],
            manualRoutes: state.runtimeManualRoutesByNodeID[nodeID] ?? [],
            ripEnabled: state.runtimeRIPEnabledByNodeID[nodeID] == true,
            dhcpClientConfiguration: state.runtimeDHCPClientConfigurationsByNodeID[nodeID]
                ?? TopologyDHCPClientConfiguration(),
            dhcpServerConfiguration: state.runtimeDHCPServerConfigurationsByNodeID[nodeID]
                ?? TopologyDHCPServerConfiguration(),
            firewallConfiguration: state.runtimeFirewallConfigurationsByNodeID[nodeID]
                ?? (state.runtimeInstalledProgramsByNodeID[nodeID]?.contains(.firewall) == true
                    ? TopologyFirewallConfiguration.javaPersonalDefaults
                    : TopologyFirewallConfiguration()),
            firewallDecisions: state.networkRuntime.state.firewallDecisions.filter { $0.nodeID == nodeID },
            switchConfiguration: state.switchConfigurationsByNodeID[nodeID],
            remoteLinkConfiguration: state.remoteLinkConfigurationsByNodeID[nodeID],
            remoteLinkStatus: state.networkRuntime.remoteLinkRuntimeStatus(nodeID: nodeID),
            switchSATEntries: state.networkRuntime.switchSATEntries(nodeID: nodeID),
            natMappings: state.networkRuntime.natMappings(gatewayNodeID: nodeID),
            portForwardingRows: state.runtimePortForwardingRowsByNodeID[nodeID] ?? [],
            packetCaptureTabs: state.networkRuntime.packetCaptureTabs(nodeID: nodeID),
            packetMessageRows: state.networkRuntime.packetCaptureMessageRows(nodeID: nodeID),
            packetLayerPath: { identity, localOnly in
                state.networkRuntime.packetLayerPath(
                    identity: identity,
                    localNodeID: localOnly ? nodeID : nil
                )
            },
            installedPrograms: state.runtimeInstalledProgramsByNodeID[nodeID] ?? [],
            activeProgram: state.runtimeActiveProgramByNodeID[nodeID],
            protocolApplicationsEnabled: appPreferences.experimentalProtocolApplicationsEnabled,
            protocolApplicationDefinitions: state.sortedProtocolApplicationDefinitions,
            installedProtocolApplicationIDs: state.runtimeInstalledProtocolApplicationIDsByNodeID[nodeID] ?? [],
            activeProtocolApplicationID: state.runtimeActiveProtocolApplicationIDByNodeID[nodeID],
            activeProtocolClientState: state.runtimeActiveProtocolApplicationIDByNodeID[nodeID].flatMap {
                state.runtimeProtocolApplicationClients[TopologyProtocolApplicationRuntimeKey(nodeID: nodeID, definitionID: $0)]
            },
            activeProtocolServerState: state.runtimeActiveProtocolApplicationIDByNodeID[nodeID].flatMap {
                state.runtimeProtocolApplicationServers[TopologyProtocolApplicationRuntimeKey(nodeID: nodeID, definitionID: $0)]
            },
            consoleEntries: state.runtimeConsoleEntriesByNodeID[nodeID] ?? [],
            terminalWorkingDirectory: state.runtimeWorkingDirectoryByNodeID[nodeID] ?? "/",
            dhcpLease: state.runtimeDHCPLeaseByNodeID[nodeID],
            dnsRecords: state.runtimeDNSServerConfigurationsByNodeID[nodeID]?.typedRecords ?? [],
            dnsRecursiveResolutionEnabled: state.runtimeDNSServerConfigurationsByNodeID[nodeID]?.recursiveResolutionEnabled ?? false,
            dnsForwardingServerIPAddress: state.runtimeDNSServerConfigurationsByNodeID[nodeID]?.forwardingServerIPAddress,
            dnsServerState: state.runtimeDNSServerSocketIDByNodeID[nodeID] != nil ? TopologyRuntimeServiceProcessState(port: 53) : nil,
            webServerState: state.runtimeWebServerByNodeID[nodeID],
            webServerConfiguration: state.runtimeWebServerConfigurationsByNodeID[nodeID] ?? TopologyRuntimeWebServerConfiguration(),
            webServerRequestLogs: state.runtimeWebServerRequestLogsByNodeID[nodeID] ?? [],
            webAdministrationConfiguration: state.runtimeWebAdministrationConfigurationsByNodeID[nodeID]
                ?? TopologyRuntimeWebAdministrationConfiguration(),
            webAdministrationRunning: node?.kind == .router || node?.kind == .gateway
                ? state.runtimeWebAdministrationByNodeID[nodeID] != nil
                : false,
            webBrowserConfiguration: state.runtimeWebBrowserConfigurationsByNodeID[nodeID] ?? TopologyRuntimeWebBrowserConfiguration(),
            webBrowserState: state.runtimeWebBrowserStateByNodeID[nodeID],
            echoServerState: state.runtimeEchoServerByNodeID[nodeID],
            virtualFileSystem: state.virtualFileSystemsByNodeID[nodeID] ?? .defaultForDevice(),
            simpleClientState: state.runtimeSimpleClientByNodeID[nodeID],
            emailClientConfiguration: state.runtimeEmailClientConfigurationsByNodeID[nodeID] ?? TopologyRuntimeEmailClientConfiguration(),
            emailClientState: state.runtimeEmailClientStateByNodeID[nodeID] ?? TopologyRuntimeEmailClientState(),
            emailServerConfiguration: state.runtimeEmailServerConfigurationsByNodeID[nodeID] ?? TopologyRuntimeEmailServerConfiguration(),
            emailServerProcessState: state.runtimeEmailServerProcessesByNodeID[nodeID] ?? TopologyRuntimeEmailServerProcessState(),
            gnutellaConfiguration: state.runtimeGnutellaConfigurationsByNodeID[nodeID] ?? TopologyRuntimeGnutellaConfiguration(),
            gnutellaSessionState: state.runtimeGnutellaSessionsByNodeID[nodeID] ?? TopologyRuntimeGnutellaSessionState(),
            fileExplorerSelection: state.runtimeFileExplorerSelectionByNodeID[nodeID],
            imageViewerSelection: state.runtimeImageViewerSelectionByNodeID[nodeID],
            textEditorSelection: state.runtimeTextEditorSelectionByNodeID[nodeID],
            textEditorDraft: state.runtimeTextEditorDraftByNodeID[nodeID],
            onSaveInterfaceConfiguration: { portID, ipAddress, subnetMask in
                send(
                    .saveRuntimeInterfaceConfiguration(
                        nodeID: nodeID,
                        portID: portID,
                        ipAddress: ipAddress,
                        subnetMask: subnetMask
                    )
                )
            },
            onSaveManualRoutes: { routes in
                send(.saveRuntimeManualRoutes(nodeID: nodeID, routes: routes))
            },
            onSetRIPEnabled: { enabled in
                send(.setRuntimeRIPEnabled(nodeID: nodeID, enabled: enabled))
            },
            onSetDHCPClientEnabled: { enabled in
                send(.setRuntimeDHCPClientEnabled(nodeID: nodeID, enabled: enabled))
            },
            onSaveDHCPServerConfiguration: { configuration in
                send(.saveRuntimeDHCPServerConfiguration(nodeID: nodeID, configuration: configuration))
            },
            onSaveFirewallConfiguration: { configuration in
                send(.saveRuntimeFirewallConfiguration(nodeID: nodeID, configuration: configuration))
            },
            onClearSwitchSAT: {
                send(.clearRuntimeSwitchSAT(nodeID: nodeID))
            },
            onResetNATTable: {
                send(.resetRuntimeNATTable(nodeID: nodeID))
            },
            onSavePortForwardingRows: { rows in
                send(.saveRuntimePortForwardingRows(nodeID: nodeID, rows: rows))
            },
            onResetPacketCapture: {
                send(.resetRuntimePacketCapture(nodeID: nil, interfaceID: nil))
            },
            onExportPacketCapture: { interfaceID in
                preparePacketCaptureExport(nodeID: nodeID, interfaceID: interfaceID)
            },
            onInstallProgram: { program in
                send(.installRuntimeProgram(nodeID: nodeID, program: program))
            },
            onUninstallProgram: { program in
                send(.uninstallRuntimeProgram(nodeID: nodeID, program: program))
            },
            onLaunchProgram: { program in
                send(.launchRuntimeProgram(nodeID: nodeID, program: program))
            },
            onCloseProgram: {
                send(.closeRuntimeProgram(nodeID: nodeID))
            },
            onInstallProtocolApplication: { definitionID in
                send(.installProtocolApplication(nodeID: nodeID, definitionID: definitionID))
            },
            onLaunchProtocolApplication: { definitionID in
                send(.launchProtocolApplication(nodeID: nodeID, definitionID: definitionID))
            },
            onCloseProtocolApplication: {
                send(.closeProtocolApplication(nodeID: nodeID))
            },
            onStartProtocolServer: { definitionID in
                send(.runtimeProtocolServerStart(nodeID: nodeID, definitionID: definitionID))
            },
            onStopProtocolServer: { definitionID in
                send(.runtimeProtocolServerStop(nodeID: nodeID, definitionID: definitionID))
            },
            onSendProtocolClientMessage: { definitionID, destination, templateID in
                send(.runtimeProtocolClientSend(
                    nodeID: nodeID,
                    definitionID: definitionID,
                    destinationIPAddress: destination,
                    templateID: templateID
                ))
            },
            onExecuteCommand: { command in
                send(.executePing(nodeID: nodeID, command: command))
            },
            isCommandRunning: state.runtimeRunningCommandsByNodeID[nodeID] != nil,
            onInterruptCommand: {
                send(.interruptRuntimeCommand(nodeID: nodeID))
            },
            onDHCPLease: { ipAddress, subnetMask in
                send(.runtimeDHCPLease(nodeID: nodeID, ipAddress: ipAddress, subnetMask: subnetMask))
            },
            onDHCPRelease: {
                send(.runtimeDHCPRelease(nodeID: nodeID))
            },
            onDNSAddTypedRecord: { hostname, recordType, target, ttlSeconds in
                send(.runtimeDNSAddTypedRecord(
                    nodeID: nodeID,
                    hostname: hostname,
                    recordType: recordType,
                    target: target,
                    ttlSeconds: ttlSeconds
                ))
            },
            onDNSRemoveTypedRecord: { record in
                send(.runtimeDNSRemoveTypedRecord(
                    nodeID: nodeID,
                    hostname: record.name.rawValue,
                    recordType: record.type,
                    target: record.target
                ))
            },
            onDNSResolveTypedRecord: { hostname, recordType in
                send(.runtimeDNSResolveTypedRecord(nodeID: nodeID, hostname: hostname, recordType: recordType))
            },
            onDNSSetRecursion: { enabled, forwarder in
                send(.runtimeDNSSetRecursion(
                    nodeID: nodeID,
                    enabled: enabled,
                    forwardingServerIPAddress: forwarder
                ))
            },
            onDNSStart: {
                send(.runtimeDNSStart(nodeID: nodeID))
            },
            onDNSStop: {
                send(.runtimeDNSStop(nodeID: nodeID))
            },
            onSaveWebServerConfiguration: { configuration in
                send(.saveRuntimeWebServerConfiguration(nodeID: nodeID, configuration: configuration))
            },
            onSaveWebAdministrationConfiguration: { configuration in
                send(.saveRuntimeWebAdministrationConfiguration(nodeID: nodeID, configuration: configuration))
            },
            onWebAdministrationStart: { port in
                send(.runtimeWebAdministrationStart(nodeID: nodeID, port: port))
            },
            onWebAdministrationStop: {
                send(.runtimeWebAdministrationStop(nodeID: nodeID))
            },
            onWebStart: { port in
                send(.runtimeWebStart(nodeID: nodeID, port: port))
            },
            onWebStop: {
                send(.runtimeWebStop(nodeID: nodeID))
            },
            onWebRestart: { port in
                send(.runtimeWebRestart(nodeID: nodeID, port: port))
            },
            onWebBrowserNavigate: { address in
                send(.runtimeWebBrowserNavigate(nodeID: nodeID, address: address))
            },
            onWebBrowserBack: {
                send(.runtimeWebBrowserBack(nodeID: nodeID))
            },
            onWebBrowserForward: {
                send(.runtimeWebBrowserForward(nodeID: nodeID))
            },
            onWebBrowserReset: {
                send(.runtimeWebBrowserReset(nodeID: nodeID))
            },
            onEchoStart: { port in
                send(.runtimeEchoStart(nodeID: nodeID, port: port))
            },
            onEchoStop: {
                send(.runtimeEchoStop(nodeID: nodeID))
            },
            onSimpleClientConnect: { destination, port, protocolKind in
                send(.runtimeSimpleClientConnect(nodeID: nodeID, destinationIPAddress: destination, port: port, protocolKind: protocolKind))
            },
            onSimpleClientSend: { message in
                send(.runtimeSimpleClientSend(nodeID: nodeID, message: message))
            },
            onSimpleClientDisconnect: {
                send(.runtimeSimpleClientDisconnect(nodeID: nodeID))
            },
            onSaveEmailClientConfiguration: { configuration in
                send(.saveRuntimeEmailClientConfiguration(nodeID: nodeID, configuration: configuration))
            },
            onSendEmail: { message in
                send(.runtimeEmailClientSend(nodeID: nodeID, message: message))
            },
            onRetrieveEmail: {
                send(.runtimeEmailClientRetrieve(nodeID: nodeID))
            },
            onDeleteEmailMessages: { folder, messageIDs in
                send(.runtimeEmailClientDeleteMessages(
                    nodeID: nodeID,
                    folder: folder,
                    messageIDs: messageIDs
                ))
            },
            onSaveEmailServerConfiguration: { configuration in
                send(.saveRuntimeEmailServerConfiguration(nodeID: nodeID, configuration: configuration))
            },
            onStartEmailServer: { configuration in
                send(.saveAndStartRuntimeEmailServer(nodeID: nodeID, configuration: configuration))
            },
            onStopEmailServer: {
                send(.runtimeEmailServerStop(nodeID: nodeID))
            },
            onSaveGnutellaConfiguration: { configuration in
                send(.saveRuntimeGnutellaConfiguration(nodeID: nodeID, configuration: configuration))
            },
            onGnutellaJoin: { bootstrapIPAddress in
                send(.runtimeGnutellaJoin(nodeID: nodeID, bootstrapIPAddress: bootstrapIPAddress))
            },
            onGnutellaResetNetwork: {
                send(.runtimeGnutellaResetNetwork(nodeID: nodeID))
            },
            onGnutellaSearch: { searchTerm in
                send(.runtimeGnutellaSearch(nodeID: nodeID, searchTerm: searchTerm))
            },
            onGnutellaClearSearchResults: {
                send(.runtimeGnutellaClearSearchResults(nodeID: nodeID))
            },
            onGnutellaDownload: { result in
                send(.runtimeGnutellaDownload(nodeID: nodeID, result: result))
            },
            onFileExplorerSelectEntry: { entryID in
                send(.runtimeFileExplorerSelectEntry(nodeID: nodeID, entryID: entryID))
            },
            onImageViewerSelectImage: { imageID in
                send(.runtimeImageViewerSelectImage(nodeID: nodeID, imageID: imageID))
            },
            onTextEditorSelectFile: { path in
                send(.runtimeTextEditorSelectFile(nodeID: nodeID, path: path))
            },
            onTextEditorUpdateDraft: { text in
                send(.runtimeTextEditorUpdateDraft(nodeID: nodeID, text: text))
            },
            onTextEditorSaveDraft: {
                send(.runtimeTextEditorSaveDraft(nodeID: nodeID))
            },
            onTextEditorResetDraft: {
                send(.runtimeTextEditorResetDraft(nodeID: nodeID))
            },
            onFileSystemCreateDirectory: { path in
                send(.runtimeFileSystemCreateDirectory(nodeID: nodeID, path: path))
            },
            onFileSystemCreateTextFile: { path, text in
                send(.runtimeFileSystemCreateTextFile(nodeID: nodeID, path: path, text: text))
            },
            onFileSystemCopyItem: { source, destination in
                send(.runtimeFileSystemCopyItem(nodeID: nodeID, sourcePath: source, destinationPath: destination))
            },
            onFileSystemMoveItem: { source, destination in
                send(.runtimeFileSystemMoveItem(nodeID: nodeID, sourcePath: source, destinationPath: destination))
            },
            onFileSystemRenameItem: { path, newName in
                send(.runtimeFileSystemRenameItem(nodeID: nodeID, path: path, newName: newName))
            },
            onFileSystemDeleteItem: { path, recursive in
                send(.runtimeFileSystemDeleteItem(nodeID: nodeID, path: path, recursive: recursive))
            },
            onClose: {
                send(.closeRuntimeDevice)
            },
            modernStyle: !showsClassicChrome,
            isDocked: isRuntimeDeviceDocked,
            onToggleDock: canDockRuntimeDevice ? toggleRuntimeDeviceDock : nil
        )
        .presentationDetents([.large])
    }
}
