import SwiftUI
import UIKit
import WebKit

func updatingPersonalFirewallConfiguration(
    _ configuration: TopologyFirewallConfiguration,
    update: (inout TopologyFirewallConfiguration) -> Void
) -> TopologyFirewallConfiguration {
    var updated = configuration
    update(&updated)
    return updated
}

enum TopologyRuntimeVirtualHostEditor {
    static func saving(
        _ host: TopologyRuntimeWebVirtualHost,
        selectedHostID: String?,
        selectedDefaultHostID: String?,
        in existing: TopologyRuntimeWebVirtualHostConfiguration?
    ) throws -> TopologyRuntimeWebVirtualHostConfiguration {
        var hosts = existing?.hosts ?? []
        if let selectedHostID {
            hosts.removeAll { $0.id == selectedHostID }
        }
        hosts.removeAll { $0.id == host.id }
        hosts.append(host)

        let previousDefaultID = selectedDefaultHostID ?? existing?.defaultHostID
        let preferredDefaultID = previousDefaultID == selectedHostID
            ? host.id
            : (previousDefaultID ?? host.id)
        let defaultHostID: String
        if hosts.contains(where: { $0.id == preferredDefaultID && $0.isEnabled }) {
            defaultHostID = preferredDefaultID
        } else if host.isEnabled {
            defaultHostID = host.id
        } else if let firstEnabled = hosts.first(where: \.isEnabled) {
            defaultHostID = firstEnabled.id
        } else {
            throw TopologyRuntimeWebVirtualHostError.defaultHostDisabled(preferredDefaultID)
        }
        return try TopologyRuntimeWebVirtualHostConfiguration(
            hosts: hosts,
            defaultHostID: defaultHostID
        )
    }

    static func removing(
        hostID: String,
        from existing: TopologyRuntimeWebVirtualHostConfiguration
    ) throws -> TopologyRuntimeWebVirtualHostConfiguration? {
        let remaining = existing.hosts.filter { $0.id != hostID }
        guard !remaining.isEmpty else { return nil }
        guard let fallbackDefault = remaining.first(where: \.isEnabled) else {
            throw TopologyRuntimeWebVirtualHostError.defaultHostDisabled(existing.defaultHostID)
        }
        let defaultHostID = remaining.contains {
            $0.id == existing.defaultHostID && $0.isEnabled
        } ? existing.defaultHostID : fallbackDefault.id
        return try TopologyRuntimeWebVirtualHostConfiguration(
            hosts: remaining,
            defaultHostID: defaultHostID
        )
    }
}

func topologyRuntimeDeviceTitle(for nodeKind: TopologyNodeKind) -> String {
    switch nodeKind {
    case .pc:
        return FiliusLocalization.t("runtime.kind.pc")
    case .notebook:
        return FiliusLocalization.t("model.notebook")
    case .networkSwitch:
        return FiliusLocalization.t("runtime.kind.switch")
    case .router:
        return FiliusLocalization.t("runtime.kind.router")
    case .gateway:
        return FiliusLocalization.t("runtime.kind.gateway")
    case .remoteLink:
        return FiliusLocalization.t("runtime.kind.remoteLink")
    case .unsupported:
        return FiliusLocalization.t("runtime.kind.unsupported")
    }
}

struct TopologyRuntimeDeviceSheet: View {
    enum RuntimeWorkspaceDestination: Equatable {
        case desktop
        case softwareManager
        case runtimeProgram(TopologyRuntimeInstallableProgram)
        case protocolApplication(TopologyProtocolApplicationDefinition)
    }

    let nodeID: UUID
    let nodeKind: TopologyNodeKind
    /// Redesign: the Mac-style desktop (Figma R3).
    var modernStyle = false
    /// Shown beside the network (true) or full screen (false).
    var isDocked = false
    /// nil where the window is too narrow to show the device beside the network.
    var onToggleDock: (() -> Void)?
    let configuration: TopologyRuntimeDeviceConfiguration?
    let interfaceConfigurations: [TopologyRuntimeInterfaceConfigurationItem]
    let manualRoutes: [TopologyRuntimeManualRoute]
    let ripEnabled: Bool
    let dhcpClientConfiguration: TopologyDHCPClientConfiguration
    let dhcpServerConfiguration: TopologyDHCPServerConfiguration
    let firewallConfiguration: TopologyFirewallConfiguration
    let firewallDecisions: [TopologyRuntimeFirewallDecision]
    let switchConfiguration: TopologySwitchConfiguration?
    let remoteLinkConfiguration: TopologyRemoteLinkConfiguration?
    let remoteLinkStatus: TopologyRemoteLinkRuntimeStatus?
    let switchSATEntries: [TopologySwitchSATEntry]
    let natMappings: [TopologyRuntimeNATMapping]
    let portForwardingRows: [TopologyGatewayPortForwardingRow]
    let packetCaptureTabs: [TopologyPacketCaptureTab]
    let packetMessageRows: [TopologyPacketMessageRow]
    let packetLayerPath: (TopologyPacketCaptureIdentity, Bool) -> TopologyPacketLayerPath
    let installedPrograms: Set<TopologyRuntimeInstallableProgram>
    let activeProgram: TopologyRuntimeInstallableProgram?
    let protocolApplicationsEnabled: Bool
    let protocolApplicationDefinitions: [TopologyProtocolApplicationDefinition]
    let installedProtocolApplicationIDs: Set<UUID>
    let activeProtocolApplicationID: UUID?
    let activeProtocolClientState: TopologyProtocolApplicationClientState?
    let activeProtocolServerState: TopologyProtocolApplicationServerState?
    let consoleEntries: [String]
    let terminalWorkingDirectory: String
    let dhcpLease: TopologyRuntimeDeviceConfiguration?
    let dnsRecords: [TopologyDNSResourceRecord]
    let dnsRecursiveResolutionEnabled: Bool
    let dnsForwardingServerIPAddress: String?
    let dnsServerState: TopologyRuntimeServiceProcessState?
    let webServerState: TopologyRuntimeServiceProcessState?
    let webServerConfiguration: TopologyRuntimeWebServerConfiguration
    let webServerRequestLogs: [TopologyRuntimeWebServerRequestLogEntry]
    let webAdministrationConfiguration: TopologyRuntimeWebAdministrationConfiguration
    let webAdministrationRunning: Bool
    let webBrowserConfiguration: TopologyRuntimeWebBrowserConfiguration
    let webBrowserState: TopologyRuntimeWebBrowserState?
    let echoServerState: TopologyRuntimeServiceProcessState?
    let virtualFileSystem: TopologyVirtualFileSystem
    let simpleClientState: TopologyRuntimeSimpleClientState?
    let emailClientConfiguration: TopologyRuntimeEmailClientConfiguration
    let emailClientState: TopologyRuntimeEmailClientState
    let emailServerConfiguration: TopologyRuntimeEmailServerConfiguration
    let emailServerProcessState: TopologyRuntimeEmailServerProcessState
    let gnutellaConfiguration: TopologyRuntimeGnutellaConfiguration
    let gnutellaSessionState: TopologyRuntimeGnutellaSessionState
    let fileExplorerSelection: String?
    let imageViewerSelection: String?
    let textEditorSelection: String?
    let textEditorDraft: String?
    let onSaveInterfaceConfiguration: (UUID, String, String) -> Void
    let onSaveManualRoutes: ([TopologyRuntimeManualRoute]) -> Void
    let onSetRIPEnabled: (Bool) -> Void
    let onSetDHCPClientEnabled: (Bool) -> Void
    let onSaveDHCPServerConfiguration: (TopologyDHCPServerConfiguration) -> Void
    let onSaveFirewallConfiguration: (TopologyFirewallConfiguration) -> Void
    let onClearSwitchSAT: () -> Void
    let onResetNATTable: () -> Void
    let onSavePortForwardingRows: ([TopologyGatewayPortForwardingRow]) -> Void
    let onResetPacketCapture: () -> Void
    let onExportPacketCapture: (UUID?) -> Void
    let onInstallProgram: (TopologyRuntimeInstallableProgram) -> Void
    let onUninstallProgram: (TopologyRuntimeInstallableProgram) -> Void
    let onLaunchProgram: (TopologyRuntimeInstallableProgram) -> Void
    let onCloseProgram: () -> Void
    let onInstallProtocolApplication: (UUID) -> Void
    let onLaunchProtocolApplication: (UUID) -> Void
    let onCloseProtocolApplication: () -> Void
    let onStartProtocolServer: (UUID) -> Void
    let onStopProtocolServer: (UUID) -> Void
    let onSendProtocolClientMessage: (UUID, String, UUID) -> Void
    let onExecuteCommand: (String) -> Void
    let isCommandRunning: Bool
    let onInterruptCommand: () -> Void
    let onDHCPLease: (String, String) -> Void
    let onDHCPRelease: () -> Void
    let onDNSAddTypedRecord: (String, TopologyDNSRecordType, String, UInt32) -> Void
    let onDNSRemoveTypedRecord: (TopologyDNSResourceRecord) -> Void
    let onDNSResolveTypedRecord: (String, TopologyDNSRecordType) -> Void
    let onDNSSetRecursion: (Bool, String) -> Void
    let onDNSStart: () -> Void
    let onDNSStop: () -> Void
    let onSaveWebServerConfiguration: (TopologyRuntimeWebServerConfiguration) -> Void
    let onSaveWebAdministrationConfiguration: (TopologyRuntimeWebAdministrationConfiguration) -> Void
    let onWebAdministrationStart: (String) -> Void
    let onWebAdministrationStop: () -> Void
    let onWebStart: (String) -> Void
    let onWebStop: () -> Void
    let onWebRestart: (String) -> Void
    let onWebBrowserNavigate: (String) -> Void
    let onWebBrowserBack: () -> Void
    let onWebBrowserForward: () -> Void
    let onWebBrowserReset: () -> Void
    let onEchoStart: (String) -> Void
    let onEchoStop: () -> Void
    let onSimpleClientConnect: (String, String, TopologyRuntimeTransportProtocol) -> Void
    let onSimpleClientSend: (String) -> Void
    let onSimpleClientDisconnect: () -> Void
    let onSaveEmailClientConfiguration: (TopologyRuntimeEmailClientConfiguration) -> Void
    let onSendEmail: (TopologyRuntimeEmailMessage) -> Void
    let onRetrieveEmail: () -> Void
    let onDeleteEmailMessages: (TopologyRuntimeEmailClientFolder, [UInt64]) -> Void
    let onSaveEmailServerConfiguration: (TopologyRuntimeEmailServerConfiguration) -> Void
    let onStartEmailServer: (TopologyRuntimeEmailServerConfiguration) -> Void
    let onStopEmailServer: () -> Void
    let onSaveGnutellaConfiguration: (TopologyRuntimeGnutellaConfiguration) -> Void
    let onGnutellaJoin: (String) -> Void
    let onGnutellaResetNetwork: () -> Void
    let onGnutellaSearch: (String) -> Void
    let onGnutellaClearSearchResults: () -> Void
    let onGnutellaDownload: (TopologyGnutellaSearchResult) -> Void
    let onFileExplorerSelectEntry: (String) -> Void
    let onImageViewerSelectImage: (String) -> Void
    let onTextEditorSelectFile: (String) -> Void
    let onTextEditorUpdateDraft: (String) -> Void
    let onTextEditorSaveDraft: () -> Void
    let onTextEditorResetDraft: () -> Void
    let onFileSystemCreateDirectory: (String) -> Void
    let onFileSystemCreateTextFile: (String, String) -> Void
    let onFileSystemCopyItem: (String, String) -> Void
    let onFileSystemMoveItem: (String, String) -> Void
    let onFileSystemRenameItem: (String, String) -> Void
    let onFileSystemDeleteItem: (String, Bool) -> Void
    let onClose: () -> Void

    @State var command: String
    @State var dhcpLeaseIPAddress: String
    @State var dhcpLeaseSubnetMask: String
    @State var dnsHostname: String
    @State var dnsTarget: String
    @State var dnsRecordType: TopologyDNSRecordType
    @State var dnsTTL: String
    @State var dnsLookupHostname: String
    @State var dnsLookupRecordType: TopologyDNSRecordType
    @State var dnsForwarder: String
    @State var dnsRecursionEnabled: Bool
    @State var webPort: String
    @State var webDocumentRoot: String
    @State var virtualHostID: String
    @State var selectedVirtualHostID: String?
    @State var selectedDefaultVirtualHostID: String?
    @State var virtualHostHostname: String
    @State var virtualHostPort: String
    @State var virtualHostDocumentRoot: String
    @State var virtualHostEnabled = true
    @State var webConfigurationError: String?
    @State var adminPort: String
    @State var adminNetworkAddress: String
    @State var adminSubnetMask: String
    @State var adminAllowedNetworks: [TopologyRuntimeWebAdministrationIPv4Network]
    @State var adminEnabled: Bool
    @State var adminConfigurationError: String?
    @State var browserAddress: String
    @State var echoPort: String
    @State var simpleClientDestination: String
    @State var simpleClientPort: String
    @State var simpleClientProtocol: TopologyRuntimeTransportProtocol
    @State var simpleClientMessage: String
    @State var protocolClientDestination: String
    @State var selectedProtocolTemplateID: UUID?
    @State var personalFirewallProtocol: TopologyFirewallProtocol = .tcp
    @State var personalFirewallPort = ""
    @State var personalFirewallSameNetwork = false
    @State var selectedFileEntryID: String
    @State var selectedImageID: String
    @State var fileExplorerDirectoryPath: String
    @State var imageViewerDirectoryPath: String
    @State var isRuntimeNetworkInfoExpanded = false
    @State var textEditorDraftInput: String
    @State var isTextEditorFileMenuExpanded = false
    @State var newFileSystemPath = "/home/new-file.txt"
    @State var newTextFileContents = ""
    @State var destinationFileSystemPath = "/home/copy.txt"
    @State var renamedFileSystemName = "renamed.txt"
    @State var installerExpanded = false
    @State var storeCategory: FiliusStoreCategory = .discover
    @State var storeSearch = ""
    @State var isDHCPConfigurationPresented = false
    @State var isFirewallConfigurationPresented = false
    @State var isNATTablePresented = false
    @State var isPortForwardingPresented = false
    @State var isPacketExchangePresented = false

    init(
        nodeID: UUID,
        nodeKind: TopologyNodeKind,
        configuration: TopologyRuntimeDeviceConfiguration?,
        interfaceConfigurations: [TopologyRuntimeInterfaceConfigurationItem],
        manualRoutes: [TopologyRuntimeManualRoute],
        ripEnabled: Bool,
        dhcpClientConfiguration: TopologyDHCPClientConfiguration,
        dhcpServerConfiguration: TopologyDHCPServerConfiguration,
        firewallConfiguration: TopologyFirewallConfiguration,
        firewallDecisions: [TopologyRuntimeFirewallDecision],
        switchConfiguration: TopologySwitchConfiguration?,
        remoteLinkConfiguration: TopologyRemoteLinkConfiguration?,
        remoteLinkStatus: TopologyRemoteLinkRuntimeStatus?,
        switchSATEntries: [TopologySwitchSATEntry],
        natMappings: [TopologyRuntimeNATMapping],
        portForwardingRows: [TopologyGatewayPortForwardingRow],
        packetCaptureTabs: [TopologyPacketCaptureTab],
        packetMessageRows: [TopologyPacketMessageRow],
        packetLayerPath: @escaping (TopologyPacketCaptureIdentity, Bool) -> TopologyPacketLayerPath,
        installedPrograms: Set<TopologyRuntimeInstallableProgram>,
        activeProgram: TopologyRuntimeInstallableProgram?,
        protocolApplicationsEnabled: Bool,
        protocolApplicationDefinitions: [TopologyProtocolApplicationDefinition],
        installedProtocolApplicationIDs: Set<UUID>,
        activeProtocolApplicationID: UUID?,
        activeProtocolClientState: TopologyProtocolApplicationClientState?,
        activeProtocolServerState: TopologyProtocolApplicationServerState?,
        consoleEntries: [String],
        terminalWorkingDirectory: String,
        dhcpLease: TopologyRuntimeDeviceConfiguration?,
        dnsRecords: [TopologyDNSResourceRecord],
        dnsRecursiveResolutionEnabled: Bool,
        dnsForwardingServerIPAddress: String?,
        dnsServerState: TopologyRuntimeServiceProcessState?,
        webServerState: TopologyRuntimeServiceProcessState?,
        webServerConfiguration: TopologyRuntimeWebServerConfiguration,
        webServerRequestLogs: [TopologyRuntimeWebServerRequestLogEntry],
        webAdministrationConfiguration: TopologyRuntimeWebAdministrationConfiguration,
        webAdministrationRunning: Bool,
        webBrowserConfiguration: TopologyRuntimeWebBrowserConfiguration,
        webBrowserState: TopologyRuntimeWebBrowserState?,
        echoServerState: TopologyRuntimeServiceProcessState?,
        virtualFileSystem: TopologyVirtualFileSystem,
        simpleClientState: TopologyRuntimeSimpleClientState?,
        emailClientConfiguration: TopologyRuntimeEmailClientConfiguration,
        emailClientState: TopologyRuntimeEmailClientState,
        emailServerConfiguration: TopologyRuntimeEmailServerConfiguration,
        emailServerProcessState: TopologyRuntimeEmailServerProcessState,
        gnutellaConfiguration: TopologyRuntimeGnutellaConfiguration,
        gnutellaSessionState: TopologyRuntimeGnutellaSessionState,
        fileExplorerSelection: String?,
        imageViewerSelection: String?,
        textEditorSelection: String?,
        textEditorDraft: String?,
        onSaveInterfaceConfiguration: @escaping (UUID, String, String) -> Void,
        onSaveManualRoutes: @escaping ([TopologyRuntimeManualRoute]) -> Void,
        onSetRIPEnabled: @escaping (Bool) -> Void,
        onSetDHCPClientEnabled: @escaping (Bool) -> Void,
        onSaveDHCPServerConfiguration: @escaping (TopologyDHCPServerConfiguration) -> Void,
        onSaveFirewallConfiguration: @escaping (TopologyFirewallConfiguration) -> Void,
        onClearSwitchSAT: @escaping () -> Void,
        onResetNATTable: @escaping () -> Void,
        onSavePortForwardingRows: @escaping ([TopologyGatewayPortForwardingRow]) -> Void,
        onResetPacketCapture: @escaping () -> Void,
        onExportPacketCapture: @escaping (UUID?) -> Void,
        onInstallProgram: @escaping (TopologyRuntimeInstallableProgram) -> Void,
        onUninstallProgram: @escaping (TopologyRuntimeInstallableProgram) -> Void,
        onLaunchProgram: @escaping (TopologyRuntimeInstallableProgram) -> Void,
        onCloseProgram: @escaping () -> Void,
        onInstallProtocolApplication: @escaping (UUID) -> Void,
        onLaunchProtocolApplication: @escaping (UUID) -> Void,
        onCloseProtocolApplication: @escaping () -> Void,
        onStartProtocolServer: @escaping (UUID) -> Void,
        onStopProtocolServer: @escaping (UUID) -> Void,
        onSendProtocolClientMessage: @escaping (UUID, String, UUID) -> Void,
        onExecuteCommand: @escaping (String) -> Void,
        isCommandRunning: Bool = false,
        onInterruptCommand: @escaping () -> Void = {},
        onDHCPLease: @escaping (String, String) -> Void,
        onDHCPRelease: @escaping () -> Void,
        onDNSAddTypedRecord: @escaping (String, TopologyDNSRecordType, String, UInt32) -> Void,
        onDNSRemoveTypedRecord: @escaping (TopologyDNSResourceRecord) -> Void,
        onDNSResolveTypedRecord: @escaping (String, TopologyDNSRecordType) -> Void,
        onDNSSetRecursion: @escaping (Bool, String) -> Void,
        onDNSStart: @escaping () -> Void,
        onDNSStop: @escaping () -> Void,
        onSaveWebServerConfiguration: @escaping (TopologyRuntimeWebServerConfiguration) -> Void,
        onSaveWebAdministrationConfiguration: @escaping (TopologyRuntimeWebAdministrationConfiguration) -> Void,
        onWebAdministrationStart: @escaping (String) -> Void,
        onWebAdministrationStop: @escaping () -> Void,
        onWebStart: @escaping (String) -> Void,
        onWebStop: @escaping () -> Void,
        onWebRestart: @escaping (String) -> Void,
        onWebBrowserNavigate: @escaping (String) -> Void,
        onWebBrowserBack: @escaping () -> Void,
        onWebBrowserForward: @escaping () -> Void,
        onWebBrowserReset: @escaping () -> Void,
        onEchoStart: @escaping (String) -> Void,
        onEchoStop: @escaping () -> Void,
        onSimpleClientConnect: @escaping (String, String, TopologyRuntimeTransportProtocol) -> Void,
        onSimpleClientSend: @escaping (String) -> Void,
        onSimpleClientDisconnect: @escaping () -> Void,
        onSaveEmailClientConfiguration: @escaping (TopologyRuntimeEmailClientConfiguration) -> Void,
        onSendEmail: @escaping (TopologyRuntimeEmailMessage) -> Void,
        onRetrieveEmail: @escaping () -> Void,
        onDeleteEmailMessages: @escaping (TopologyRuntimeEmailClientFolder, [UInt64]) -> Void,
        onSaveEmailServerConfiguration: @escaping (TopologyRuntimeEmailServerConfiguration) -> Void,
        onStartEmailServer: @escaping (TopologyRuntimeEmailServerConfiguration) -> Void,
        onStopEmailServer: @escaping () -> Void,
        onSaveGnutellaConfiguration: @escaping (TopologyRuntimeGnutellaConfiguration) -> Void,
        onGnutellaJoin: @escaping (String) -> Void,
        onGnutellaResetNetwork: @escaping () -> Void,
        onGnutellaSearch: @escaping (String) -> Void,
        onGnutellaClearSearchResults: @escaping () -> Void,
        onGnutellaDownload: @escaping (TopologyGnutellaSearchResult) -> Void,
        onFileExplorerSelectEntry: @escaping (String) -> Void,
        onImageViewerSelectImage: @escaping (String) -> Void,
        onTextEditorSelectFile: @escaping (String) -> Void,
        onTextEditorUpdateDraft: @escaping (String) -> Void,
        onTextEditorSaveDraft: @escaping () -> Void,
        onTextEditorResetDraft: @escaping () -> Void,
        onFileSystemCreateDirectory: @escaping (String) -> Void,
        onFileSystemCreateTextFile: @escaping (String, String) -> Void,
        onFileSystemCopyItem: @escaping (String, String) -> Void,
        onFileSystemMoveItem: @escaping (String, String) -> Void,
        onFileSystemRenameItem: @escaping (String, String) -> Void,
        onFileSystemDeleteItem: @escaping (String, Bool) -> Void,
        onClose: @escaping () -> Void,
        modernStyle: Bool = false,
        isDocked: Bool = false,
        onToggleDock: (() -> Void)? = nil
    ) {
        self.modernStyle = modernStyle
        self.isDocked = isDocked
        self.onToggleDock = onToggleDock
        self.nodeID = nodeID
        self.nodeKind = nodeKind
        self.configuration = configuration
        self.interfaceConfigurations = interfaceConfigurations
        self.manualRoutes = manualRoutes
        self.ripEnabled = ripEnabled
        self.dhcpClientConfiguration = dhcpClientConfiguration
        self.dhcpServerConfiguration = dhcpServerConfiguration
        self.firewallConfiguration = firewallConfiguration
        self.firewallDecisions = firewallDecisions
        self.switchConfiguration = switchConfiguration
        self.remoteLinkConfiguration = remoteLinkConfiguration
        self.remoteLinkStatus = remoteLinkStatus
        self.switchSATEntries = switchSATEntries
        self.natMappings = natMappings
        self.portForwardingRows = portForwardingRows
        self.packetCaptureTabs = packetCaptureTabs
        self.packetMessageRows = packetMessageRows
        self.packetLayerPath = packetLayerPath
        self.installedPrograms = installedPrograms
        self.activeProgram = activeProgram
        self.protocolApplicationsEnabled = protocolApplicationsEnabled
        self.protocolApplicationDefinitions = protocolApplicationDefinitions
        self.installedProtocolApplicationIDs = installedProtocolApplicationIDs
        self.activeProtocolApplicationID = activeProtocolApplicationID
        self.activeProtocolClientState = activeProtocolClientState
        self.activeProtocolServerState = activeProtocolServerState
        self.consoleEntries = consoleEntries
        self.terminalWorkingDirectory = terminalWorkingDirectory
        self.dhcpLease = dhcpLease
        self.dnsRecords = dnsRecords
        self.dnsRecursiveResolutionEnabled = dnsRecursiveResolutionEnabled
        self.dnsForwardingServerIPAddress = dnsForwardingServerIPAddress
        self.dnsServerState = dnsServerState
        self.webServerState = webServerState
        self.webServerConfiguration = webServerConfiguration
        self.webServerRequestLogs = webServerRequestLogs
        self.webAdministrationConfiguration = webAdministrationConfiguration
        self.webAdministrationRunning = webAdministrationRunning
        self.webBrowserConfiguration = webBrowserConfiguration
        self.webBrowserState = webBrowserState
        self.echoServerState = echoServerState
        self.virtualFileSystem = virtualFileSystem
        self.simpleClientState = simpleClientState
        self.emailClientConfiguration = emailClientConfiguration
        self.emailClientState = emailClientState
        self.emailServerConfiguration = emailServerConfiguration
        self.emailServerProcessState = emailServerProcessState
        self.gnutellaConfiguration = gnutellaConfiguration
        self.gnutellaSessionState = gnutellaSessionState
        self.fileExplorerSelection = fileExplorerSelection
        self.imageViewerSelection = imageViewerSelection
        self.textEditorSelection = textEditorSelection
        self.textEditorDraft = textEditorDraft
        self.onSaveInterfaceConfiguration = onSaveInterfaceConfiguration
        self.onSaveManualRoutes = onSaveManualRoutes
        self.onSetRIPEnabled = onSetRIPEnabled
        self.onSetDHCPClientEnabled = onSetDHCPClientEnabled
        self.onSaveDHCPServerConfiguration = onSaveDHCPServerConfiguration
        self.onSaveFirewallConfiguration = onSaveFirewallConfiguration
        self.onClearSwitchSAT = onClearSwitchSAT
        self.onResetNATTable = onResetNATTable
        self.onSavePortForwardingRows = onSavePortForwardingRows
        self.onResetPacketCapture = onResetPacketCapture
        self.onExportPacketCapture = onExportPacketCapture
        self.onInstallProgram = onInstallProgram
        self.onUninstallProgram = onUninstallProgram
        self.onLaunchProgram = onLaunchProgram
        self.onCloseProgram = onCloseProgram
        self.onInstallProtocolApplication = onInstallProtocolApplication
        self.onLaunchProtocolApplication = onLaunchProtocolApplication
        self.onCloseProtocolApplication = onCloseProtocolApplication
        self.onStartProtocolServer = onStartProtocolServer
        self.onStopProtocolServer = onStopProtocolServer
        self.onSendProtocolClientMessage = onSendProtocolClientMessage
        self.onExecuteCommand = onExecuteCommand
        self.isCommandRunning = isCommandRunning
        self.onInterruptCommand = onInterruptCommand
        self.onDHCPLease = onDHCPLease
        self.onDHCPRelease = onDHCPRelease
        self.onDNSAddTypedRecord = onDNSAddTypedRecord
        self.onDNSRemoveTypedRecord = onDNSRemoveTypedRecord
        self.onDNSResolveTypedRecord = onDNSResolveTypedRecord
        self.onDNSSetRecursion = onDNSSetRecursion
        self.onDNSStart = onDNSStart
        self.onDNSStop = onDNSStop
        self.onSaveWebServerConfiguration = onSaveWebServerConfiguration
        self.onSaveWebAdministrationConfiguration = onSaveWebAdministrationConfiguration
        self.onWebAdministrationStart = onWebAdministrationStart
        self.onWebAdministrationStop = onWebAdministrationStop
        self.onWebStart = onWebStart
        self.onWebStop = onWebStop
        self.onWebRestart = onWebRestart
        self.onWebBrowserNavigate = onWebBrowserNavigate
        self.onWebBrowserBack = onWebBrowserBack
        self.onWebBrowserForward = onWebBrowserForward
        self.onWebBrowserReset = onWebBrowserReset
        self.onEchoStart = onEchoStart
        self.onEchoStop = onEchoStop
        self.onSimpleClientConnect = onSimpleClientConnect
        self.onSimpleClientSend = onSimpleClientSend
        self.onSimpleClientDisconnect = onSimpleClientDisconnect
        self.onSaveEmailClientConfiguration = onSaveEmailClientConfiguration
        self.onSendEmail = onSendEmail
        self.onRetrieveEmail = onRetrieveEmail
        self.onDeleteEmailMessages = onDeleteEmailMessages
        self.onSaveEmailServerConfiguration = onSaveEmailServerConfiguration
        self.onStartEmailServer = onStartEmailServer
        self.onStopEmailServer = onStopEmailServer
        self.onSaveGnutellaConfiguration = onSaveGnutellaConfiguration
        self.onGnutellaJoin = onGnutellaJoin
        self.onGnutellaResetNetwork = onGnutellaResetNetwork
        self.onGnutellaSearch = onGnutellaSearch
        self.onGnutellaClearSearchResults = onGnutellaClearSearchResults
        self.onGnutellaDownload = onGnutellaDownload
        self.onFileExplorerSelectEntry = onFileExplorerSelectEntry
        self.onImageViewerSelectImage = onImageViewerSelectImage
        self.onTextEditorSelectFile = onTextEditorSelectFile
        self.onTextEditorUpdateDraft = onTextEditorUpdateDraft
        self.onTextEditorSaveDraft = onTextEditorSaveDraft
        self.onTextEditorResetDraft = onTextEditorResetDraft
        self.onFileSystemCreateDirectory = onFileSystemCreateDirectory
        self.onFileSystemCreateTextFile = onFileSystemCreateTextFile
        self.onFileSystemCopyItem = onFileSystemCopyItem
        self.onFileSystemMoveItem = onFileSystemMoveItem
        self.onFileSystemRenameItem = onFileSystemRenameItem
        self.onFileSystemDeleteItem = onFileSystemDeleteItem
        self.onClose = onClose

        _command = State(initialValue: "")
        _dhcpLeaseIPAddress = State(initialValue: dhcpLease?.ipAddress ?? "")
        _dhcpLeaseSubnetMask = State(initialValue: dhcpLease?.subnetMask ?? "")
        _dnsHostname = State(initialValue: "")
        _dnsTarget = State(initialValue: "")
        _dnsRecordType = State(initialValue: .address)
        _dnsTTL = State(initialValue: String(TopologyDNSResourceRecord.defaultTTLSeconds))
        _dnsLookupHostname = State(initialValue: "")
        _dnsLookupRecordType = State(initialValue: .address)
        _dnsForwarder = State(initialValue: dnsForwardingServerIPAddress ?? "")
        _dnsRecursionEnabled = State(initialValue: dnsRecursiveResolutionEnabled)
        _webPort = State(initialValue: String(webServerState?.port ?? webServerConfiguration.port))
        _webDocumentRoot = State(initialValue: webServerConfiguration.documentRoot)
        let initialVirtualHost = webServerConfiguration.virtualHostConfiguration?.hosts.first
        _virtualHostID = State(initialValue: initialVirtualHost?.id ?? "default")
        _selectedVirtualHostID = State(initialValue: initialVirtualHost?.id)
        _selectedDefaultVirtualHostID = State(
            initialValue: webServerConfiguration.virtualHostConfiguration?.defaultHostID
        )
        _virtualHostHostname = State(initialValue: initialVirtualHost?.authority.hostname ?? "")
        _virtualHostPort = State(initialValue: initialVirtualHost?.authority.port.map(String.init) ?? "")
        _virtualHostDocumentRoot = State(initialValue: initialVirtualHost?.documentRoot ?? webServerConfiguration.documentRoot)
        _virtualHostEnabled = State(initialValue: initialVirtualHost?.isEnabled ?? true)
        _webConfigurationError = State(initialValue: nil)
        _adminConfigurationError = State(initialValue: nil)
        _adminPort = State(initialValue: String(webAdministrationConfiguration.port))
        _adminNetworkAddress = State(initialValue: "")
        _adminSubnetMask = State(initialValue: "255.255.255.0")
        _adminAllowedNetworks = State(initialValue: webAdministrationConfiguration.accessPolicy.allowedSourceNetworks)
        _adminEnabled = State(initialValue: webAdministrationConfiguration.accessPolicy.isEnabled)
        _browserAddress = State(initialValue: webBrowserState?.address ?? (webBrowserConfiguration.lastHost.isEmpty ? "" : "http://\(webBrowserConfiguration.lastHost):\(webBrowserConfiguration.lastPort)\(webBrowserConfiguration.lastPath)"))
        _echoPort = State(initialValue: String(echoServerState?.port ?? 55555))
        _simpleClientDestination = State(initialValue: simpleClientState?.destinationIPAddress ?? "")
        _simpleClientPort = State(initialValue: String(simpleClientState?.destinationPort ?? 55555))
        _simpleClientProtocol = State(initialValue: simpleClientState?.protocolKind ?? .tcp)
        _simpleClientMessage = State(initialValue: "")
        _protocolClientDestination = State(initialValue: activeProtocolClientState?.destinationIPAddress ?? "")
        let activeDefinition = protocolApplicationDefinitions.first { $0.id == activeProtocolApplicationID }
        _selectedProtocolTemplateID = State(initialValue: activeDefinition?.clientMessageTemplates.first?.id)
        let files = virtualFileSystem.allEntries().filter { $0.content.isFile }
        let images = files.filter { $0.content.isImage }
        let initialFileSelection = fileExplorerSelection ?? files.first?.path ?? ""
        let initialImageSelection = imageViewerSelection ?? images.first?.path ?? ""
        _selectedFileEntryID = State(initialValue: initialFileSelection)
        _selectedImageID = State(initialValue: initialImageSelection)
        _fileExplorerDirectoryPath = State(initialValue: Self.initialDirectoryPath(
            for: initialFileSelection,
            in: virtualFileSystem
        ))
        _imageViewerDirectoryPath = State(initialValue: Self.initialDirectoryPath(
            for: initialImageSelection,
            in: virtualFileSystem
        ))
        _textEditorDraftInput = State(initialValue: textEditorDraft ?? "")
    }

    var runtimeDockButtonTitle: String {
        FiliusLocalization.t(isDocked ? "runtime.device.undock" : "runtime.device.dock")
    }

    var runtimeDockButtonSymbol: String {
        isDocked ? "arrow.up.left.and.arrow.down.right" : "rectangle.righthalf.inset.filled"
    }

    var body: some View {
        NavigationStack {
            Group {
                if isDesktopRuntimeNode && modernStyle {
                    modernDesktopSection
                        .padding(6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if isDesktopRuntimeNode {
                    runtimeDesktopWorkspaceSection
                        .padding(6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            runtimeHeader
                            runtimeInfrastructureContent

                            if nodeKind != .unsupported {
                                packetExchangeDestinationLink
                            }
                        }
                        .padding(16)
                    }
                    .accessibilityIdentifier("runtime.device.scroll")
                }
            }
            .background(FiliusExperienceTokens.runtimeWindowSurface)
            .navigationTitle(FiliusLocalization.t("ui.10e5fb22ae76"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !isDesktopRuntimeNode, let onToggleDock {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(action: onToggleDock) {
                            Label(runtimeDockButtonTitle, systemImage: runtimeDockButtonSymbol)
                        }
                        .accessibilityIdentifier("runtime.device.dock")
                    }
                }
                if !isDesktopRuntimeNode {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(FiliusLocalization.t("ui.e9b450d14bc2"), action: onClose)
                            .accessibilityIdentifier("runtime.device.close")
                    }
                }
            }
            .toolbar(isDesktopRuntimeNode ? .hidden : .visible, for: .navigationBar)
        }
        .sheet(isPresented: $isDHCPConfigurationPresented) {
            TopologyDHCPConfigurationView(
                nodeKind: nodeKind,
                configuration: dhcpServerConfiguration,
                subnetMask: dhcpServerSubnetMask,
                gatewayIPAddress: dhcpServerGatewayIPAddress,
                dnsServerIPAddress: dhcpServerDNSServerIPAddress,
                onSave: onSaveDHCPServerConfiguration
            )
            .presentationDetents([.height(380), .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $isFirewallConfigurationPresented) {
            TopologyFirewallConfigurationView(
                configuration: firewallConfiguration,
                onSave: onSaveFirewallConfiguration
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $isNATTablePresented) {
            TopologyNATTableView(
                mappings: natMappings,
                onReset: onResetNATTable
            )
            .presentationDetents([.height(240), .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $isPortForwardingPresented) {
            TopologyPortForwardingView(
                rows: portForwardingRows,
                onSave: onSavePortForwardingRows
            )
            .presentationDetents([.height(420), .large])
            .presentationDragIndicator(.visible)
        }
        .accessibilityIdentifier("runtime.device.sheet")
        // The new design follows dark mode; classic was drawn for light only.
        .preferredColorScheme(modernStyle ? nil : .light)
        .onChange(of: nodeID) {
            synchronizeServiceFields()
            synchronizeDesktopSuiteFields()
            fileExplorerDirectoryPath = Self.initialDirectoryPath(
                for: selectedFileEntryID,
                in: virtualFileSystem
            )
            imageViewerDirectoryPath = Self.initialDirectoryPath(
                for: selectedImageID,
                in: virtualFileSystem
            )
            command = ""
            installerExpanded = false
            isRuntimeNetworkInfoExpanded = false
        }
        .onChange(of: dhcpLease) {
            synchronizeServiceFields()
        }
        .onChange(of: webServerState) {
            synchronizeServiceFields()
        }
        .onChange(of: echoServerState) {
            synchronizeServiceFields()
        }
        .onChange(of: simpleClientState) {
            synchronizeServiceFields()
        }
        .onChange(of: activeProtocolApplicationID) { _, newValue in
            guard let definition = protocolApplicationDefinitions.first(where: { $0.id == newValue }) else {
                selectedProtocolTemplateID = nil
                return
            }
            selectedProtocolTemplateID = definition.clientMessageTemplates.first?.id
            protocolClientDestination = activeProtocolClientState?.destinationIPAddress ?? ""
        }
        .onChange(of: installedPrograms) {
            if !hasCommandPromptInstalled {
                command = ""
            }
        }
        .onChange(of: fileExplorerSelection) { _, newValue in
            synchronizeDesktopSuiteFields()
            if let newValue {
                selectedFileEntryID = newValue
                fileExplorerDirectoryPath = Self.initialDirectoryPath(for: newValue, in: virtualFileSystem)
            }
        }
        .onChange(of: imageViewerSelection) { _, newValue in
            synchronizeDesktopSuiteFields()
            if let newValue {
                selectedImageID = newValue
                imageViewerDirectoryPath = Self.initialDirectoryPath(for: newValue, in: virtualFileSystem)
            }
        }
        .onChange(of: textEditorSelection) { _, _ in
            textEditorDraftInput = textEditorDraft ?? ""
        }
        .onChange(of: virtualFileSystem) {
            synchronizeDesktopSuiteFields()
        }
        .onChange(of: textEditorDraft) { _, newValue in
            textEditorDraftInput = newValue ?? ""
        }
    }

    var deviceTitle: String {
        topologyRuntimeDeviceTitle(for: nodeKind)
    }

    func synchronizeServiceFields() {
        dhcpLeaseIPAddress = dhcpLease?.ipAddress ?? ""
        dhcpLeaseSubnetMask = dhcpLease?.subnetMask ?? ""
        webPort = String(webServerState?.port ?? 80)
        echoPort = String(echoServerState?.port ?? 55555)
        simpleClientDestination = simpleClientState?.destinationIPAddress ?? ""
        simpleClientPort = String(simpleClientState?.destinationPort ?? 55555)
        simpleClientProtocol = simpleClientState?.protocolKind ?? .tcp
    }

    func synchronizeDesktopSuiteFields() {
        let files = virtualFileSystem.allEntries().filter { $0.content.isFile }
        let images = files.filter { $0.content.isImage }
        selectedFileEntryID = fileExplorerSelection ?? files.first?.path ?? ""
        selectedImageID = imageViewerSelection ?? images.first?.path ?? ""
        if existingDirectoryPath(fileExplorerDirectoryPath) != fileExplorerDirectoryPath {
            fileExplorerDirectoryPath = Self.initialDirectoryPath(
                for: selectedFileEntryID,
                in: virtualFileSystem
            )
        }
        if existingDirectoryPath(imageViewerDirectoryPath) != imageViewerDirectoryPath {
            imageViewerDirectoryPath = Self.initialDirectoryPath(
                for: selectedImageID,
                in: virtualFileSystem
            )
        }
        textEditorDraftInput = textEditorDraft ?? ""
    }
}

extension TopologyRuntimeInstallableProgram {
    var desktopName: String {
        switch self {
        case .commandPrompt:
            return FiliusLocalization.t("runtime.app.cmd")
        case .fileExplorer:
            return FiliusLocalization.t("runtime.app.fileExplorer")
        case .imageViewer:
            return FiliusLocalization.t("runtime.app.imageViewer")
        case .textEditor:
            return FiliusLocalization.t("runtime.app.textEditor")
        case .webServer:
            return FiliusLocalization.t("runtime.app.webServer")
        case .webBrowser:
            return FiliusLocalization.t("runtime.app.webBrowser")
        case .echoServer:
            return FiliusLocalization.t("runtime.app.echoServer")
        case .simpleClient:
            return FiliusLocalization.t("runtime.app.simpleClient")
        case .dnsServer:
            return FiliusLocalization.t("runtime.app.dnsServer")
        case .dhcpServer:
            return FiliusLocalization.t("runtime.app.dhcpServer")
        case .firewall:
            return FiliusLocalization.t("runtime.app.firewall")
        case .emailClient:
            return FiliusLocalization.t("runtime.app.emailClient")
        case .emailServer:
            return FiliusLocalization.t("runtime.app.emailServer")
        case .gnutella:
            return FiliusLocalization.t("runtime.app.gnutella")
        }
    }

    var desktopDescription: String {
        switch self {
        case .commandPrompt:
            return FiliusLocalization.t("runtime.app.cmd.description")
        case .fileExplorer:
            return FiliusLocalization.t("runtime.app.fileExplorer.description")
        case .imageViewer:
            return FiliusLocalization.t("runtime.app.imageViewer.description")
        case .textEditor:
            return FiliusLocalization.t("runtime.app.textEditor.description")
        case .webServer:
            return FiliusLocalization.t("runtime.app.webServer.description")
        case .webBrowser:
            return FiliusLocalization.t("runtime.app.webBrowser.description")
        case .echoServer:
            return FiliusLocalization.t("runtime.app.echoServer.description")
        case .simpleClient:
            return FiliusLocalization.t("runtime.app.simpleClient.description")
        case .dnsServer:
            return FiliusLocalization.t("runtime.app.dnsServer.description")
        case .dhcpServer:
            return FiliusLocalization.t("runtime.app.dhcpServer.description")
        case .firewall:
            return FiliusLocalization.t("runtime.app.firewall.description")
        case .emailClient:
            return FiliusLocalization.t("runtime.app.emailClient.description")
        case .emailServer:
            return FiliusLocalization.t("runtime.app.emailServer.description")
        case .gnutella:
            return FiliusLocalization.t("runtime.app.gnutella.description")
        }
    }

    var desktopIconRelativePath: String {
        switch self {
        case .commandPrompt:
            return "desktop/icon_terminal.png"
        case .fileExplorer:
            return "desktop/icon_filebrowser.png"
        case .imageViewer:
            return "desktop/icon_imageviewer.png"
        case .textEditor:
            return "desktop/icon_texteditor.png"
        case .webServer:
            return "desktop/icon_webserver.png"
        case .webBrowser:
            return "desktop/icon_browser.png"
        case .echoServer:
            return "desktop/icon_serverbaustein.png"
        case .simpleClient:
            return "desktop/icon_clientbaustein.png"
        case .dnsServer:
            return "desktop/icon_dns.png"
        case .dhcpServer:
            return "desktop/icon_serverbaustein.png"
        case .firewall:
            return "desktop/icon_firewall.png"
        case .emailClient:
            return "desktop/icon_emailprogramm.png"
        case .emailServer:
            return "desktop/icon_emailserver.png"
        case .gnutella:
            return "desktop/icon_peertopeer.png"
        }
    }

    var fallbackSystemImage: String {
        switch self {
        case .commandPrompt:
            return "terminal"
        case .fileExplorer:
            return "folder"
        case .imageViewer:
            return "photo"
        case .textEditor:
            return "text.alignleft"
        case .webServer:
            return "network"
        case .webBrowser:
            return "safari"
        case .echoServer:
            return "dot.radiowaves.left.and.right"
        case .simpleClient:
            return "arrow.left.arrow.right.circle"
        case .dnsServer:
            return "globe"
        case .dhcpServer:
            return "server.rack"
        case .firewall:
            return "shield"
        case .emailClient:
            return "envelope"
        case .emailServer:
            return "mail.stack"
        case .gnutella:
            return "point.3.connected.trianglepath.dotted"
        }
    }
}

extension String {
    func ifEmpty(_ fallback: String) -> String {
        isEmpty ? fallback : self
    }
}


// MARK: - Java packet, message, and layer-path viewers

/// Email client workspace used by the runtime device sheet.
///
/// This local implementation keeps the existing account/compose/mailbox flows in
/// the bounded sheet file while adding the message actions that are backed by the
/// reducer. The pure reply and deletion rules remain in `TopologyEmailActions`.
struct TopologyRuntimeEmailReplyDeletionView: View {
    private enum MailboxSection: String, CaseIterable, Identifiable {
        case account
        case compose
        case inbox
        case sent
        case logs

        var id: String { rawValue }
        var localizationKey: String { "email.client.section.\(rawValue)" }
    }

    private struct PendingDeletion: Identifiable {
        let folder: TopologyRuntimeEmailClientFolder
        let messageID: UInt64
        let subject: String

        var id: String { "\(folder.rawValue)-\(messageID)" }
    }

    let configuration: TopologyRuntimeEmailClientConfiguration
    let state: TopologyRuntimeEmailClientState
    let onSaveConfiguration: (TopologyRuntimeEmailClientConfiguration) -> Void
    let onSend: (TopologyRuntimeEmailMessage) -> Void
    let onRetrieve: () -> Void
    let onDeleteMessages: (TopologyRuntimeEmailClientFolder, [UInt64]) -> Void

    @State private var selectedSection: MailboxSection = .account
    @State private var name: String
    @State private var email: String
    @State private var username: String
    @State private var password: String
    @State private var smtpHost: String
    @State private var smtpPort: String
    @State private var pop3Host: String
    @State private var pop3Port: String
    @State private var composeTo = ""
    @State private var composeCC = ""
    @State private var composeBCC = ""
    @State private var composeSubject = ""
    @State private var composeBody = ""
    @State private var pendingDeletion: PendingDeletion?
    @State private var actionError: String?

    init(
        configuration: TopologyRuntimeEmailClientConfiguration,
        state: TopologyRuntimeEmailClientState,
        onSaveConfiguration: @escaping (TopologyRuntimeEmailClientConfiguration) -> Void,
        onSend: @escaping (TopologyRuntimeEmailMessage) -> Void,
        onRetrieve: @escaping () -> Void,
        onDeleteMessages: @escaping (TopologyRuntimeEmailClientFolder, [UInt64]) -> Void
    ) {
        self.configuration = configuration
        self.state = state
        self.onSaveConfiguration = onSaveConfiguration
        self.onSend = onSend
        self.onRetrieve = onRetrieve
        self.onDeleteMessages = onDeleteMessages
        _name = State(initialValue: configuration.name)
        _email = State(initialValue: configuration.email)
        _username = State(initialValue: configuration.username)
        _password = State(initialValue: configuration.password)
        _smtpHost = State(initialValue: configuration.smtpHost)
        _smtpPort = State(initialValue: String(configuration.smtpPort))
        _pop3Host = State(initialValue: configuration.pop3Host)
        _pop3Port = State(initialValue: String(configuration.pop3Port))
    }

    var body: some View {
        Form {
            statusSection
            Section {
                Picker(FiliusLocalization.t("email.client.section.label"), selection: $selectedSection) {
                    ForEach(MailboxSection.allCases) { section in
                        Text(FiliusLocalization.t(section.localizationKey)).tag(section)
                    }
                }
                .pickerStyle(.menu)
                .frame(minHeight: 44)
                .accessibilityIdentifier("email.client.section")
            }
            selectedContent
        }
        .accessibilityIdentifier("email.client.view")
        .confirmationDialog(
            FiliusLocalization.t("email.message.delete.confirm.title"),
            isPresented: deletionConfirmationBinding,
            titleVisibility: .visible
        ) {
            Button(FiliusLocalization.t("email.message.delete"), role: .destructive) {
                guard let pendingDeletion else { return }
                onDeleteMessages(pendingDeletion.folder, [pendingDeletion.messageID])
                self.pendingDeletion = nil
            }
            Button(FiliusLocalization.t("ui.07af7cb30fca"), role: .cancel) {
                pendingDeletion = nil
            }
        } message: {
            Text(FiliusLocalization.t("email.message.delete.confirm.message"))
        }
        .alert(
            FiliusLocalization.t("email.message.action.failed"),
            isPresented: actionErrorBinding,
            presenting: actionError
        ) { _ in
            Button(FiliusLocalization.t("ui.9ce3bd4224c8"), role: .cancel) {
                actionError = nil
            }
        } message: { error in
            Text(error)
        }
        .onChange(of: configuration) { _, newConfiguration in
            name = newConfiguration.name
            email = newConfiguration.email
            username = newConfiguration.username
            password = newConfiguration.password
            smtpHost = newConfiguration.smtpHost
            smtpPort = String(newConfiguration.smtpPort)
            pop3Host = newConfiguration.pop3Host
            pop3Port = String(newConfiguration.pop3Port)
        }
    }

    private var deletionConfirmationBinding: Binding<Bool> {
        Binding(
            get: { pendingDeletion != nil },
            set: { isPresented in
                if !isPresented { pendingDeletion = nil }
            }
        )
    }

    private var actionErrorBinding: Binding<Bool> {
        Binding(
            get: { actionError != nil },
            set: { isPresented in
                if !isPresented { actionError = nil }
            }
        )
    }

    @ViewBuilder private var selectedContent: some View {
        switch selectedSection {
        case .account:
            accountSection
        case .compose:
            composeSection
        case .inbox:
            messageSection(
                titleKey: "email.client.inbox.title",
                emptyKey: "email.client.inbox.empty",
                folder: .inbox,
                messages: configuration.inbox,
                identifier: "email.client.inbox"
            )
        case .sent:
            messageSection(
                titleKey: "email.client.sent.title",
                emptyKey: "email.client.sent.empty",
                folder: .sent,
                messages: configuration.sent,
                identifier: "email.client.sent"
            )
        case .logs:
            logsSection
        }
    }

    private var emailStatusLocalizationKey: String {
        if state.lastError != nil {
            return "email.client.status.error"
        }
        if state.activeOperation == "retrieving" {
            return "email.client.status.retrieving"
        }
        if state.isBusy {
            return "email.client.status.sending"
        }
        return "email.client.status.idle"
    }

    private var statusSection: some View {
        Section(FiliusLocalization.t("email.client.status.section")) {
            LabeledContent(
                FiliusLocalization.t("email.status.label"),
                value: FiliusLocalization.t(emailStatusLocalizationKey)
            )
            if let lastError = state.lastError, !lastError.isEmpty {
                Text(lastError)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("email.client.status.detail")
            }
            Button(action: onRetrieve) {
                Label(
                    FiliusLocalization.t("email.client.retrieve"),
                    systemImage: "arrow.down.circle"
                )
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .frame(minHeight: 44)
            .disabled(state.isBusy)
            .accessibilityIdentifier("email.client.retrieve")
        }
    }

    private var accountSection: some View {
        Section(FiliusLocalization.t("email.client.account.title")) {
            emailField("email.client.account.name", text: $name, identifier: "email.client.account.name")
            emailField("email.client.account.address", text: $email, identifier: "email.client.account.address", keyboard: .emailAddress)
            emailField("email.client.account.username", text: $username, identifier: "email.client.account.username")
            VStack(alignment: .leading, spacing: 4) {
                Text(FiliusLocalization.t("email.client.account.password"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                SecureField(FiliusLocalization.t("email.client.account.password"), text: $password)
                    .textContentType(.password)
                    .textFieldStyle(.roundedBorder)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("email.client.account.password")
            }
            emailField("email.client.account.smtpHost", text: $smtpHost, identifier: "email.client.account.smtpHost")
            emailField("email.client.account.smtpPort", text: $smtpPort, identifier: "email.client.account.smtpPort", keyboard: .numberPad)
            emailField("email.client.account.pop3Host", text: $pop3Host, identifier: "email.client.account.pop3Host")
            emailField("email.client.account.pop3Port", text: $pop3Port, identifier: "email.client.account.pop3Port", keyboard: .numberPad)
            Button(action: saveConfiguration) {
                Label(
                    FiliusLocalization.t("email.client.account.save"),
                    systemImage: "square.and.arrow.down"
                )
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .frame(minHeight: 44)
            .accessibilityIdentifier("email.client.account.save")
        }
    }

    private var composeSection: some View {
        Section(FiliusLocalization.t("email.client.compose.title")) {
            emailField("email.client.compose.to", text: $composeTo, identifier: "email.client.compose.to", keyboard: .emailAddress)
            emailField("email.client.compose.cc", text: $composeCC, identifier: "email.client.compose.cc", keyboard: .emailAddress)
            emailField("email.client.compose.bcc", text: $composeBCC, identifier: "email.client.compose.bcc", keyboard: .emailAddress)
            emailField("email.client.compose.subject", text: $composeSubject, identifier: "email.client.compose.subject")
            VStack(alignment: .leading, spacing: 4) {
                Text(FiliusLocalization.t("email.client.compose.body"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextEditor(text: $composeBody)
                    .frame(minHeight: 160)
                    .accessibilityLabel(FiliusLocalization.t("email.client.compose.body"))
                    .accessibilityIdentifier("email.client.compose.body")
            }
            Button(action: sendComposedMessage) {
                Label(
                    FiliusLocalization.t("email.client.compose.send"),
                    systemImage: "paperplane"
                )
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .frame(minHeight: 44)
            .disabled(state.isBusy)
            .accessibilityIdentifier("email.client.compose.send")
        }
    }

    private func messageSection(
        titleKey: String,
        emptyKey: String,
        folder: TopologyRuntimeEmailClientFolder,
        messages: [TopologyRuntimeEmailMessage],
        identifier: String
    ) -> some View {
        Section(FiliusLocalization.t(titleKey)) {
            if messages.isEmpty {
                Text(FiliusLocalization.t(emptyKey))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(messages, id: \.id) { message in
                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: 8) {
                            messageAddressLine("email.message.from", addresses: [message.from])
                            messageAddressLine("email.message.to", addresses: message.to)
                            if !message.cc.isEmpty {
                                messageAddressLine("email.message.cc", addresses: message.cc)
                            }
                            if !message.bcc.isEmpty {
                                messageAddressLine("email.message.bcc", addresses: message.bcc)
                            }
                            Divider()
                            Text(message.body.isEmpty ? FiliusLocalization.t("email.message.emptyBody") : message.body)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 8) { messageActionButtons(message, folder: folder) }
                                VStack(spacing: 8) { messageActionButtons(message, folder: folder) }
                            }
                        }
                        .padding(.vertical, 4)
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(message.subject.isEmpty ? FiliusLocalization.t("email.message.noSubject") : message.subject)
                                .font(.headline)
                            Text(message.from.javaString)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if let receivedAtMilliseconds = message.receivedAtMilliseconds {
                                Text(String(receivedAtMilliseconds))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("\(identifier).message.\(message.id)")
                }
            }
        }
    }

    @ViewBuilder private func messageActionButtons(
        _ message: TopologyRuntimeEmailMessage,
        folder: TopologyRuntimeEmailClientFolder
    ) -> some View {
        Button {
            prepareReply(to: message, mode: .reply)
        } label: {
            Label(FiliusLocalization.t("email.message.reply"), systemImage: "arrowshape.turn.up.left")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .accessibilityIdentifier("email.message.\(message.id).reply")

        Button {
            prepareReply(to: message, mode: .replyAll)
        } label: {
            Label(FiliusLocalization.t("email.message.replyAll"), systemImage: "arrowshape.turn.up.left.2")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .accessibilityIdentifier("email.message.\(message.id).replyAll")

        Button(role: .destructive) {
            pendingDeletion = PendingDeletion(
                folder: folder,
                messageID: message.id,
                subject: message.subject
            )
        } label: {
            Label(FiliusLocalization.t("email.message.delete"), systemImage: "trash")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .accessibilityIdentifier("email.message.\(message.id).delete")
    }

    private var logsSection: some View {
        Section(FiliusLocalization.t("email.logs.title")) {
            let entries = Array(state.logs.suffix(50))
            if entries.isEmpty {
                Text(FiliusLocalization.t("email.logs.empty"))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(entries, id: \.id) { entry in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(String(entry.timestampMilliseconds))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(FiliusLocalization.t(
                            "email.logs.entry",
                            entry.protocolName,
                            entry.direction,
                            entry.message
                        ))
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                    }
                    .accessibilityIdentifier("email.client.log.\(entry.id)")
                }
            }
        }
    }

    private func saveConfiguration() {
        var updated = configuration
        updated.name = name
        updated.email = email
        updated.username = username
        updated.password = password
        updated.smtpHost = smtpHost
        updated.smtpPort = Int(smtpPort) ?? 0
        updated.pop3Host = pop3Host
        updated.pop3Port = Int(pop3Port) ?? 0
        onSaveConfiguration(updated)
    }

    private func sendComposedMessage() {
        let message = TopologyRuntimeEmailMessage(
            from: configuration.address,
            to: parsedEmailAddresses(composeTo),
            cc: parsedEmailAddresses(composeCC),
            bcc: parsedEmailAddresses(composeBCC),
            subject: composeSubject,
            body: composeBody
        )
        onSend(message)
    }

    private func prepareReply(
        to message: TopologyRuntimeEmailMessage,
        mode: TopologyRuntimeEmailReplyMode
    ) {
        do {
            let draft = try TopologyEmailActions.replyDraft(
                to: message,
                from: configuration.address,
                mode: mode
            )
            composeTo = draft.to.map(\.javaString).joined(separator: ", ")
            composeCC = draft.cc.map(\.javaString).joined(separator: ", ")
            composeBCC = ""
            composeSubject = draft.subject
            composeBody = draft.body
            selectedSection = .compose
        } catch {
            actionError = error.localizedDescription
        }
    }

    private func parsedEmailAddresses(_ rawValue: String) -> [TopologyRuntimeEmailAddress] {
        rawValue
            .split(whereSeparator: { $0 == "," || $0 == ";" || $0 == "\n" })
            .compactMap { token in
                let value = String(token).trimmingCharacters(in: .whitespacesAndNewlines)
                return TopologyRuntimeEmailAddress(javaString: value)
            }
    }

    private func messageAddressLine(
        _ key: String,
        addresses: [TopologyRuntimeEmailAddress]
    ) -> some View {
        LabeledContent(
            FiliusLocalization.t(key),
            value: addresses.map(\.javaString).joined(separator: ", ")
        )
        .font(.caption)
    }

    private func emailField(
        _ key: String,
        text: Binding<String>,
        identifier: String,
        keyboard: UIKeyboardType = .default
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(FiliusLocalization.t(key))
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField(FiliusLocalization.t(key), text: text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(keyboard)
                .textFieldStyle(.roundedBorder)
                .frame(minHeight: 44)
                .accessibilityIdentifier(identifier)
        }
    }
}
