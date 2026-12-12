import SwiftUI
import UIKit
import WebKit

extension TopologyRuntimeDeviceSheet {
    func runtimeApplicationChrome(
        title: String,
        program: TopologyRuntimeInstallableProgram? = nil,
        systemImage: String = "app",
        status: String?,
        backIdentifier: String = "runtime.workspace.back",
        onBack: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 10) {
            if let program {
                RuntimeDesktopProgramIcon(program: program, compact: true)
                    .frame(width: 36, height: 36)
            } else {
                Image(systemName: systemImage)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                    .accessibilityIdentifier("runtime.workspace.title")
                if let status {
                    Label(
                        status,
                        systemImage: status == FiliusLocalization.t("runtime.workspace.running")
                            ? "circle.fill"
                            : "circle"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(
                        status == FiliusLocalization.t("runtime.workspace.running")
                            ? Color.green
                            : Color.secondary
                    )
                }
            }

            Spacer(minLength: 8)

            Button(action: onBack) {
                Label(FiliusLocalization.t("runtime.workspace.backToDesktop"), systemImage: "xmark")
                    .labelStyle(.titleAndIcon)
            }
            .buttonStyle(.bordered)
            .tint(.red)
            .accessibilityIdentifier(backIdentifier)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.workspace.chrome")
    }

    func runtimeServiceStatus(for program: TopologyRuntimeInstallableProgram) -> String? {
        let isRunning: Bool
        switch program {
        case .webServer: isRunning = webServerState != nil
        case .echoServer: isRunning = echoServerState != nil
        case .dnsServer: isRunning = dnsServerState != nil
        case .emailServer: isRunning = emailServerProcessState.isRunning
        case .gnutella: isRunning = gnutellaSessionState.isRunning
        default: return nil
        }
        return isRunning ? FiliusLocalization.t("runtime.workspace.running") : FiliusLocalization.t("runtime.workspace.stopped")
    }

    func protocolServiceStatus(for definition: TopologyProtocolApplicationDefinition) -> String? {
        guard definition.role == .server else { return nil }
        return activeProtocolServerState == nil
            ? FiliusLocalization.t("runtime.workspace.stopped")
            : FiliusLocalization.t("runtime.workspace.running")
    }

    func localizedProtocolRole(_ role: TopologyProtocolApplicationRole) -> String {
        FiliusLocalization.t(role == .client ? "protocol.role.client" : "protocol.role.server")
    }

    func protocolApplicationShell(definition: TopologyProtocolApplicationDefinition) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(FiliusLocalization.t(
                "protocol.builder.summary",
                localizedProtocolRole(definition.role),
                definition.transport.displayName,
                Int(definition.port)
            ))
            .font(.caption)
            .foregroundStyle(.secondary)

            if definition.role == .server {
                Text(activeProtocolServerState == nil
                    ? FiliusLocalization.t("protocol.runtime.server.stopped")
                    : FiliusLocalization.t("protocol.runtime.server.running"))
                    .font(.subheadline.weight(.semibold))
                HStack {
                    Button(FiliusLocalization.t("protocol.runtime.start")) {
                        onStartProtocolServer(definition.id)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(activeProtocolServerState != nil)
                    Button(FiliusLocalization.t("protocol.runtime.stop")) {
                        onStopProtocolServer(definition.id)
                    }
                    .buttonStyle(.bordered)
                    .disabled(activeProtocolServerState == nil)
                }
                Text(FiliusLocalization.t("protocol.runtime.firstMatch", definition.responseRules.count))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                protocolRuntimeLog(activeProtocolServerState?.logs ?? [])
            } else {
                TextField(FiliusLocalization.t("protocol.runtime.destination"), text: $protocolClientDestination)
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("runtime.device.protocol.destination")
                Picker(FiliusLocalization.t("protocol.runtime.message"), selection: $selectedProtocolTemplateID) {
                    ForEach(definition.clientMessageTemplates) { template in
                        Text(template.name).tag(Optional(template.id))
                    }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("runtime.device.protocol.message")
                Button(FiliusLocalization.t("protocol.runtime.send")) {
                    guard let selectedProtocolTemplateID else { return }
                    onSendProtocolClientMessage(definition.id, protocolClientDestination, selectedProtocolTemplateID)
                }
                .buttonStyle(.borderedProminent)
                .disabled(selectedProtocolTemplateID == nil || protocolClientDestination.isEmpty)
                .accessibilityIdentifier("runtime.device.protocol.send")
                protocolRuntimeLog(activeProtocolClientState?.logs ?? [])
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemBackground))
        .clipShape(.rect(cornerRadius: 10))
        .accessibilityIdentifier("runtime.device.protocol.appShell")
    }

    func localizedProtocolRuntimeDirection(_ direction: String) -> String {
        switch direction {
        case "system": return FiliusLocalization.t("protocol.runtime.direction.system")
        case "outbound": return FiliusLocalization.t("protocol.runtime.direction.outbound")
        case "inbound": return FiliusLocalization.t("protocol.runtime.direction.inbound")
        case "error": return FiliusLocalization.t("protocol.runtime.direction.error")
        case "timeout": return FiliusLocalization.t("protocol.runtime.direction.timeout")
        case "unmatched": return FiliusLocalization.t("protocol.runtime.direction.unmatched")
        default: return direction
        }
    }

    func protocolRuntimeLog(_ entries: [TopologyProtocolApplicationRuntimeLogEntry]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(FiliusLocalization.t("protocol.runtime.log")).font(.caption.weight(.semibold))
            if entries.isEmpty {
                Text(FiliusLocalization.t("protocol.runtime.log.empty"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(entries.suffix(20)) { entry in
                    Text(FiliusLocalization.t(
                        "protocol.runtime.log.entry",
                        entry.timestampMilliseconds,
                        localizedProtocolRuntimeDirection(entry.direction),
                        entry.message
                    ))
                        .font(.caption2.monospaced())
                        .textSelection(.enabled)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    func appShellSection(for program: TopologyRuntimeInstallableProgram) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            switch program {
            case .commandPrompt:
                EmptyView()

            case .fileExplorer:
                fileExplorerShell
                consoleSection

            case .imageViewer:
                imageViewerShell
                consoleSection

            case .textEditor:
                textEditorShell
                consoleSection

            case .dnsServer:
                dnsServiceShell
                consoleSection

            case .dhcpServer:
                dhcpServiceShell
                consoleSection

            case .webServer:
                webServerShell
                consoleSection

            case .webBrowser:
                webBrowserShell
                consoleSection

            case .echoServer:
                echoServerShell
                consoleSection

            case .simpleClient:
                simpleClientShell
                consoleSection

            case .firewall:
                personalFirewallShell

            case .emailClient:
                emailClientShell
                consoleSection

            case .emailServer:
                emailServerShell
                consoleSection

            case .gnutella:
                gnutellaShell
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.device.appShell.\(program.rawValue)")
    }

    var gnutellaShell: some View {
        TopologyRuntimeGnutellaView(
            configuration: gnutellaConfiguration,
            session: gnutellaSessionState,
            fileSystem: virtualFileSystem,
            onSaveConfiguration: onSaveGnutellaConfiguration,
            onJoin: onGnutellaJoin,
            onResetNetwork: onGnutellaResetNetwork,
            onSearch: onGnutellaSearch,
            onClearSearchResults: onGnutellaClearSearchResults,
            onDownload: onGnutellaDownload
        )
    }

    var emailClientShell: some View {
        TopologyRuntimeEmailReplyDeletionView(
            configuration: emailClientConfiguration,
            state: emailClientState,
            onSaveConfiguration: onSaveEmailClientConfiguration,
            onSend: onSendEmail,
            onRetrieve: onRetrieveEmail,
            onDeleteMessages: onDeleteEmailMessages
        )
    }

    var emailServerShell: some View {
        TopologyRuntimeEmailServerView(
            configuration: emailServerConfiguration,
            processState: emailServerProcessState,
            configurationFields: { configuration in
                TopologyRuntimeEmailServerView.ConfigurationFields(
                    domain: configuration.domain,
                    smtpPort: String(TopologyRuntimeEmailServerConfiguration.smtpPort),
                    pop3Port: String(configuration.pop3Port)
                )
            },
            accounts: { $0.accounts },
            accountFields: { account in
                let names = splitEmailAccountName(account.name)
                return TopologyRuntimeEmailServerView.AccountFields(
                    id: account.username.lowercased(),
                    username: account.username,
                    password: account.password,
                    firstName: names.first,
                    lastName: names.last,
                    mailboxCount: account.mailbox.count
                )
            },
            stateFields: { process in
                TopologyRuntimeEmailServerView.StateFields(
                    isRunning: process.isRunning,
                    statusLocalizationKey: process.isRunning ? "email.server.status.running" : "email.server.status.stopped"
                )
            },
            logs: { $0.logs },
            logFields: { entry in
                TopologyRuntimeEmailServerView.LogFields(
                    id: String(entry.id),
                    timestamp: String(entry.timestampMilliseconds),
                    message: FiliusLocalization.t("email.logs.entry", entry.protocolName, entry.direction, entry.message)
                )
            },
            onSaveConfiguration: { fields in
                let pop3Port = Int(fields.pop3Port) ?? 0
                var configuration = emailServerConfiguration
                configuration.domain = fields.domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                configuration.pop3Port = pop3Port
                onSaveEmailServerConfiguration(configuration)
            },
            onAddAccount: { draft in
                var configuration = emailServerConfiguration
                configuration.accounts.append(emailServerAccount(from: draft, mailbox: []))
                onSaveEmailServerConfiguration(configuration)
            },
            onUpdateAccount: { accountID, draft in
                var configuration = emailServerConfiguration
                guard let index = configuration.accounts.firstIndex(where: { $0.username.lowercased() == accountID.lowercased() })
                else { return }
                configuration.accounts[index] = emailServerAccount(from: draft, mailbox: configuration.accounts[index].mailbox)
                onSaveEmailServerConfiguration(configuration)
            },
            onDeleteAccount: { accountID in
                var configuration = emailServerConfiguration
                configuration.accounts.removeAll { $0.username.lowercased() == accountID.lowercased() }
                onSaveEmailServerConfiguration(configuration)
            },
            onMoveAccount: { accountID, destinationIndex in
                var configuration = emailServerConfiguration
                guard let sourceIndex = configuration.accounts.firstIndex(where: { $0.username.lowercased() == accountID.lowercased() }),
                      configuration.accounts.indices.contains(destinationIndex)
                else { return }
                let account = configuration.accounts.remove(at: sourceIndex)
                configuration.accounts.insert(account, at: destinationIndex)
                onSaveEmailServerConfiguration(configuration)
            },
            onStart: { fields in
                let pop3Port = Int(fields.pop3Port) ?? 0
                var configuration = emailServerConfiguration
                configuration.domain = fields.domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                configuration.pop3Port = pop3Port
                onStartEmailServer(configuration)
            },
            onStop: onStopEmailServer
        )
    }

    func parsedEmailAddresses(_ rawValue: String) -> [TopologyRuntimeEmailAddress] {
        rawValue
            .split(whereSeparator: { $0 == "," || $0 == ";" || $0 == "\n" })
            .map { token in
                let value = String(token).trimmingCharacters(in: .whitespacesAndNewlines)
                return TopologyRuntimeEmailAddress(javaString: value)
                    ?? TopologyRuntimeEmailAddress(mailAddress: value)
            }
    }

    func splitEmailAccountName(_ name: String) -> (first: String, last: String) {
        let parts = name.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard let first = parts.first else { return ("", "") }
        return (first, parts.dropFirst().joined(separator: " "))
    }

    func emailServerAccount(
        from draft: TopologyRuntimeEmailServerView.AccountDraft,
        mailbox: [TopologyRuntimeEmailMessage]
    ) -> TopologyRuntimeEmailServerAccount {
        TopologyRuntimeEmailServerAccount(
            username: draft.username,
            password: draft.password,
            name: [draft.firstName, draft.lastName]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: " "),
            mailbox: mailbox
        )
    }

    var personalFirewallShell: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(
                FiliusLocalization.t("runtime.firewall.enabled"),
                isOn: Binding(
                    get: { firewallConfiguration.isActive },
                    set: { value in updatePersonalFirewall { $0.isActive = value } }
                )
            )
            .accessibilityIdentifier("runtime.device.app.firewall.enabled")

            Toggle(
                FiliusLocalization.t("runtime.firewall.allowICMP"),
                isOn: Binding(
                    get: { !firewallConfiguration.dropICMP },
                    set: { value in updatePersonalFirewall { $0.dropICMP = !value } }
                )
            )
            .disabled(!firewallConfiguration.isActive)
            .accessibilityIdentifier("runtime.device.app.firewall.allowICMP")

            Toggle(
                FiliusLocalization.t("runtime.firewall.filterUDP"),
                isOn: Binding(
                    get: { firewallConfiguration.filterUDP },
                    set: { value in updatePersonalFirewall { $0.filterUDP = value } }
                )
            )
            .disabled(!firewallConfiguration.isActive)
            .accessibilityIdentifier("runtime.device.app.firewall.filterUDP")

            Divider()

            Text(FiliusLocalization.t("runtime.firewall.allowRules"))
                .font(.subheadline.weight(.semibold))

            Picker(FiliusLocalization.t("runtime.firewall.protocol"), selection: $personalFirewallProtocol) {
                Text("TCP").tag(TopologyFirewallProtocol.tcp)
                Text("UDP").tag(TopologyFirewallProtocol.udp)
                Text(FiliusLocalization.t("runtime.firewall.protocol.all")).tag(TopologyFirewallProtocol.all)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("runtime.device.app.firewall.protocol")

            TextField(FiliusLocalization.t("runtime.firewall.port"), text: $personalFirewallPort)
                .keyboardType(.numberPad)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("runtime.device.app.firewall.port")

            Toggle(FiliusLocalization.t("runtime.firewall.sameNetwork"), isOn: $personalFirewallSameNetwork)
                .accessibilityIdentifier("runtime.device.app.firewall.sameNetwork")

            Button(FiliusLocalization.t("runtime.firewall.addRule")) {
                guard let port = personalFirewallPortValue else { return }
                updatePersonalFirewall { configuration in
                    configuration.rules.append(
                        TopologyFirewallRule(
                            sourceIPAddress: personalFirewallSameNetwork
                                ? TopologyFirewallRule.directlyConnectedSourceMarker : "",
                            port: port,
                            protocolType: personalFirewallProtocol,
                            action: .accept
                        )
                    )
                }
                personalFirewallPort = ""
            }
            .buttonStyle(.borderedProminent)
            .disabled(personalFirewallPortValue == nil)
            .accessibilityIdentifier("runtime.device.app.firewall.addRule")

            if firewallConfiguration.rules.isEmpty {
                Text(FiliusLocalization.t("runtime.firewall.noRules"))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(firewallConfiguration.rules.enumerated()), id: \.offset) { index, rule in
                    HStack(spacing: 8) {
                        Text(personalFirewallRuleLabel(rule))
                            .font(.caption.monospaced())
                        Spacer(minLength: 8)
                        Button(FiliusLocalization.t("runtime.firewall.deleteRule"), role: .destructive) {
                            updatePersonalFirewall { configuration in
                                guard configuration.rules.indices.contains(index) else { return }
                                configuration.rules.remove(at: index)
                            }
                        }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("runtime.device.app.firewall.deleteRule.\(index)")
                    }
                }
            }

            Divider()

            Text(FiliusLocalization.t("runtime.firewall.decisionLog"))
                .font(.subheadline.weight(.semibold))
            if firewallDecisions.isEmpty {
                Text(FiliusLocalization.t("runtime.firewall.noDecisions"))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(firewallDecisions.suffix(40).reversed().enumerated()), id: \.offset) { _, decision in
                    Text(FiliusLocalization.t(
                        "runtime.firewall.decision",
                        String(decision.packetIdentity),
                        decision.accepted
                            ? FiliusLocalization.t("runtime.firewall.accepted")
                            : FiliusLocalization.t("runtime.firewall.dropped"),
                        decision.ruleIndex.map { String($0 + 1) } ?? "â€”"
                    ))
                    .font(.caption.monospaced())
                    .foregroundStyle(decision.accepted ? Color.secondary : Color.red)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.device.app.firewall.shell")
    }

    var personalFirewallPortValue: Int? {
        guard let value = Int(personalFirewallPort), (0...65_535).contains(value) else { return nil }
        return value
    }

    func updatePersonalFirewall(_ update: (inout TopologyFirewallConfiguration) -> Void) {
        onSaveFirewallConfiguration(
            updatingPersonalFirewallConfiguration(firewallConfiguration, update: update)
        )
    }

    func personalFirewallRuleLabel(_ rule: TopologyFirewallRule) -> String {
        FiliusLocalization.t(
            "runtime.firewall.rule",
            rule.protocolType.javaLabel,
            String(rule.port),
            rule.sourceIPAddress == TopologyFirewallRule.directlyConnectedSourceMarker
                ? FiliusLocalization.t("runtime.firewall.scope.sameNetwork")
                : FiliusLocalization.t("runtime.firewall.scope.allSenders")
        )
    }

    var dnsServiceRecords: [TopologyDNSResourceRecord] {
        dnsRecords.sorted(by: TopologyDNSResourceRecord.deterministicOrder)
    }

    static func initialDirectoryPath(
        for selectedPath: String,
        in fileSystem: TopologyVirtualFileSystem
    ) -> String {
        guard !selectedPath.isEmpty,
              let selectedEntry = try? fileSystem.entry(at: selectedPath)
        else { return "/" }
        return selectedEntry.content.isDirectory ? selectedEntry.path : selectedEntry.parentPath
    }

    func existingDirectoryPath(_ path: String) -> String {
        guard let entry = try? virtualFileSystem.entry(at: path), entry.content.isDirectory else {
            return "/"
        }
        return entry.path
    }

    var fileExplorerCurrentDirectoryPath: String {
        existingDirectoryPath(fileExplorerDirectoryPath)
    }

    var imageViewerCurrentDirectoryPath: String {
        existingDirectoryPath(imageViewerDirectoryPath)
    }

    var fileExplorerEntries: [TopologyVirtualFileEntry] {
        (try? virtualFileSystem.entries(in: fileExplorerCurrentDirectoryPath)) ?? []
    }

    var imageViewerEntries: [TopologyVirtualFileEntry] {
        ((try? virtualFileSystem.entries(in: imageViewerCurrentDirectoryPath)) ?? []).filter {
            $0.content.isDirectory || $0.content.isImage
        }
    }

    var textEditorEntries: [TopologyVirtualFileEntry] {
        virtualFileSystem.allEntries().filter {
            if case .text = $0.content { return true }
            return false
        }
    }

    func runtimeDirectoryNavigationBar(
        currentPath: String,
        backIdentifier: String,
        pathIdentifier: String,
        onBack: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 8) {
            Button(action: onBack) {
                Label(FiliusLocalization.t("runtime.workspace.parentFolder"), systemImage: "chevron.up")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.bordered)
            .disabled(currentPath == "/")
            .accessibilityLabel(FiliusLocalization.t("runtime.workspace.parentFolder"))
            .accessibilityIdentifier(backIdentifier)

            Label(currentPath, systemImage: "folder.fill")
                .font(.caption.monospaced())
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color(uiColor: .tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityLabel(FiliusLocalization.t("runtime.workspace.currentFolder", currentPath))
                .accessibilityIdentifier(pathIdentifier)
        }
    }

    var fileExplorerShell: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(FiliusLocalization.t("ui.700869dc5e37"))
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("runtime.device.app.file.title")

            Text(FiliusLocalization.t("ui.61393f28c0fd"))
                .font(.caption)
                .foregroundStyle(.secondary)

            runtimeDirectoryNavigationBar(
                currentPath: fileExplorerCurrentDirectoryPath,
                backIdentifier: "runtime.device.app.file.back",
                pathIdentifier: "runtime.device.app.file.path",
                onBack: {
                    fileExplorerDirectoryPath = TopologyVirtualFileSystem.parentPath(
                        ofNormalizedPath: fileExplorerCurrentDirectoryPath
                    )
                }
            )

            Text(FiliusLocalization.plural(
                "runtime.files",
                count: fileExplorerEntries.filter { $0.content.isFile }.count
            ))
            .font(.caption2)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("runtime.device.app.file.count")

            ForEach(fileExplorerEntries) { entry in
                if entry.content.isDirectory {
                    Button {
                        fileExplorerDirectoryPath = entry.path
                    } label: {
                        runtimeFileEntryLabel(entry, selected: false)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel(FiliusLocalization.t("runtime.workspace.openFolder", entry.name))
                    .accessibilityIdentifier("runtime.device.app.file.open.\(entry.path)")
                } else {
                    Button {
                        selectedFileEntryID = entry.path
                        onFileExplorerSelectEntry(entry.path)
                    } label: {
                        runtimeFileEntryLabel(entry, selected: selectedFileEntryID == entry.path)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("runtime.device.app.file.select.\(entry.path)")
                }
            }

            if fileExplorerEntries.isEmpty {
                Text(FiliusLocalization.t("runtime.workspace.folderEmpty"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()
            TextField(FiliusLocalization.t("runtime.field.absolutePath"), text: $newFileSystemPath)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("runtime.device.app.file.newPath")
            TextField(FiliusLocalization.t("runtime.field.textFileContents"), text: $newTextFileContents)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("runtime.device.app.file.newText")
            HStack(spacing: 8) {
                Button(FiliusLocalization.t("ui.d8eddd700a83")) { onFileSystemCreateDirectory(newFileSystemPath) }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("runtime.device.app.file.createDirectory")
                Button(FiliusLocalization.t("ui.97492ab50012")) { onFileSystemCreateTextFile(newFileSystemPath, newTextFileContents) }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("runtime.device.app.file.createTextFile")
            }

            TextField(FiliusLocalization.t("runtime.field.copyMoveDestination"), text: $destinationFileSystemPath)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("runtime.device.app.file.destination")
            HStack(spacing: 8) {
                Button(FiliusLocalization.t("ui.af74f7c5362a")) { onFileSystemCopyItem(selectedFileEntryID, destinationFileSystemPath) }
                    .buttonStyle(.bordered)
                    .disabled(selectedFileEntryID.isEmpty)
                Button(FiliusLocalization.t("ui.76cdb9507216")) { onFileSystemMoveItem(selectedFileEntryID, destinationFileSystemPath) }
                    .buttonStyle(.bordered)
                    .disabled(selectedFileEntryID.isEmpty)
            }

            TextField(FiliusLocalization.t("runtime.field.newName"), text: $renamedFileSystemName)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("runtime.device.app.file.rename")
            HStack(spacing: 8) {
                Button(FiliusLocalization.t("ui.d3f4cb898fbe")) { onFileSystemRenameItem(selectedFileEntryID, renamedFileSystemName) }
                    .buttonStyle(.bordered)
                    .disabled(selectedFileEntryID.isEmpty)
                Button(FiliusLocalization.t("ui.f6fdbe48dc54"), role: .destructive) { onFileSystemDeleteItem(selectedFileEntryID, true) }
                    .buttonStyle(.bordered)
                    .disabled(selectedFileEntryID.isEmpty)
            }

            Text(FiliusLocalization.t("runtime.selected", selectedFileEntryID.ifEmpty(FiliusLocalization.t("ui.fallback.none"))))
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("runtime.device.app.file.selected")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.device.app.file.shell")
    }

    func runtimeFileEntryLabel(
        _ entry: TopologyVirtualFileEntry,
        selected: Bool
    ) -> some View {
        HStack {
            Image(systemName: fileSystemIcon(for: entry, selected: selected))
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                    .font(.caption.monospaced())
                Text(entry.path)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if entry.content.isDirectory {
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            } else if selected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }
        }
    }

    var imageViewerShell: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(FiliusLocalization.t("ui.6b84bca7ebef"))
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("runtime.device.app.image.title")

            runtimeDirectoryNavigationBar(
                currentPath: imageViewerCurrentDirectoryPath,
                backIdentifier: "runtime.device.app.image.back",
                pathIdentifier: "runtime.device.app.image.path",
                onBack: {
                    imageViewerDirectoryPath = TopologyVirtualFileSystem.parentPath(
                        ofNormalizedPath: imageViewerCurrentDirectoryPath
                    )
                }
            )

            ForEach(imageViewerEntries) { entry in
                if entry.content.isDirectory {
                    Button {
                        imageViewerDirectoryPath = entry.path
                    } label: {
                        HStack {
                            Image(systemName: "folder.fill")
                            Text(entry.name)
                                .font(.caption.monospaced())
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.forward")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel(FiliusLocalization.t("runtime.workspace.openFolder", entry.name))
                    .accessibilityIdentifier("runtime.device.app.image.open.\(entry.path)")
                } else {
                    Button {
                        selectedImageID = entry.path
                        onImageViewerSelectImage(entry.path)
                    } label: {
                        HStack {
                            Image(systemName: selectedImageID == entry.path ? "photo.fill" : "photo")
                            Text(entry.name)
                                .font(.caption.monospaced())
                            Spacer(minLength: 8)
                            if selectedImageID == entry.path {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            }
                        }
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("runtime.device.app.image.select.\(entry.path)")
                }
            }

            if let image = selectedVirtualImage {
                Image(uiImage: image)
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 180)
                    .accessibilityLabel(FiliusLocalization.t("runtime.virtualImage", selectedImageID))
                    .accessibilityIdentifier("runtime.device.app.image.preview")
            } else if imageViewerEntries.isEmpty {
                Text(FiliusLocalization.t("runtime.workspace.folderHasNoImages"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text(FiliusLocalization.t("runtime.viewing", selectedImageID.ifEmpty(FiliusLocalization.t("ui.fallback.none"))))
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("runtime.device.app.image.selected")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.device.app.image.shell")
    }

    var textEditorShell: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(FiliusLocalization.t("ui.35b97fcdedac"))
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("runtime.device.app.text.title")

            VStack(alignment: .leading, spacing: 4) {
                Text(FiliusLocalization.t("ui.ee3d21a8808c"))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button {
                    isTextEditorFileMenuExpanded.toggle()
                } label: {
                    HStack(spacing: 8) {
                        Text(selectedTextEditorPath)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 8)
                        Image(systemName: isTextEditorFileMenuExpanded ? "chevron.up" : "chevron.down")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("runtime.device.app.text.file")

                if isTextEditorFileMenuExpanded {
                    VStack(spacing: 0) {
                        ForEach(textEditorEntries) { entry in
                            Button {
                                isTextEditorFileMenuExpanded = false
                                guard entry.path != textEditorSelection else { return }
                                onTextEditorSelectFile(entry.path)
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: entry.path == selectedTextEditorPath ? "checkmark" : "circle")
                                        .opacity(entry.path == selectedTextEditorPath ? 1 : 0)
                                    Text(entry.path)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Spacer(minLength: 8)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("runtime.device.app.text.file.option.\(entry.path)")

                            if entry.id != textEditorEntries.last?.id {
                                Divider()
                            }
                        }
                    }
                    .background(Color(uiColor: .secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                    }
                }
            }

            TextEditor(text: $textEditorDraftInput)
                .font(.caption.monospaced())
                .frame(minHeight: 130)
                .padding(4)
                .background(Color(uiColor: .systemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityIdentifier("runtime.device.app.text.input")

            HStack(spacing: 8) {
                Button(FiliusLocalization.t("ui.b63f828f806f")) { onTextEditorUpdateDraft(textEditorDraftInput) }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("runtime.device.app.text.apply")
                Button(FiliusLocalization.t("ui.437f4cef0fbb")) { onTextEditorSaveDraft() }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("runtime.device.app.text.save")
                Button(FiliusLocalization.t("ui.cce7155371fc")) {
                    onTextEditorResetDraft()
                    textEditorDraftInput = textEditorDraft ?? ""
                }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("runtime.device.app.text.reset")
            }

            Text(textEditorStatus)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("runtime.device.app.text.status")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.device.app.text.shell")
        .onAppear(perform: synchronizeDesktopSuiteFields)
        .onDisappear { isTextEditorFileMenuExpanded = false }
    }

    var selectedTextEditorPath: String {
        textEditorSelection ?? textEditorEntries.first?.path ?? ""
    }

    var selectedVirtualImage: UIImage? {
        guard let entry = try? virtualFileSystem.entry(at: selectedImageID),
              case let .image(data, _) = entry.content
        else { return nil }
        return UIImage(data: data)
    }

    func fileSystemIcon(for entry: TopologyVirtualFileEntry, selected: Bool) -> String {
        if entry.content.isDirectory { return selected ? "folder.fill" : "folder" }
        if entry.content.isImage { return selected ? "photo.fill" : "photo" }
        if case .text = entry.content { return selected ? "doc.text.fill" : "doc.text" }
        return selected ? "doc.fill" : "doc"
    }

    var dnsServiceShell: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(FiliusLocalization.t("ui.f8e963997a67"))
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("runtime.device.app.dns.title")

            HStack(spacing: 8) {
                Text(dnsServerState == nil ? FiliusLocalization.t("runtime.workspace.stopped") : FiliusLocalization.t("runtime.dnsStatus"))
                    .font(.caption)
                    .foregroundStyle(dnsServerState == nil ? Color.secondary : Color.green)
                    .accessibilityIdentifier("runtime.device.app.dns.status")
                Button(dnsServerState == nil ? FiliusLocalization.t("runtime.dns.start") : FiliusLocalization.t("runtime.dns.stop")) {
                    if dnsServerState == nil { onDNSStart() } else { onDNSStop() }
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("runtime.device.app.dns.lifecycle")
            }

            Toggle(FiliusLocalization.t("runtime.dns.recursive"), isOn: $dnsRecursionEnabled)
                .accessibilityIdentifier("runtime.device.app.dns.recursive")

            TextField(FiliusLocalization.t("runtime.dns.forwarder"), text: $dnsForwarder)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.numbersAndPunctuation)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("runtime.device.app.dns.forwarder")

            Button(FiliusLocalization.t("common.save")) {
                onDNSSetRecursion(dnsRecursionEnabled, dnsForwarder)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("runtime.device.app.dns.recursion.save")

            Text(FiliusLocalization.t("runtime.dns.recordType"))
                .font(.caption.weight(.semibold))
            Picker(FiliusLocalization.t("runtime.dns.recordType"), selection: $dnsRecordType) {
                ForEach(TopologyDNSRecordType.allCases, id: \.self) { type in
                    Text(type.rawValue).tag(type)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("runtime.device.app.dns.recordType")

            TextField(FiliusLocalization.t("runtime.field.hostname"), text: $dnsHostname)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("runtime.device.app.dns.hostname")

            TextField(dnsRecordType == .address ? FiliusLocalization.t("runtime.field.ipv4Target") : FiliusLocalization.t("runtime.dns.target"), text: $dnsTarget)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(dnsRecordType == .address ? .numbersAndPunctuation : .URL)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("runtime.device.app.dns.target")

            TextField(FiliusLocalization.t("runtime.dns.ttl"), text: $dnsTTL)
                .keyboardType(.numberPad)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("runtime.device.app.dns.ttl")

            Button(FiliusLocalization.t("ui.26e7da5e099a")) {
                guard let ttl = UInt32(dnsTTL.trimmingCharacters(in: .whitespacesAndNewlines)), ttl > 0 else { return }
                onDNSAddTypedRecord(dnsHostname, dnsRecordType, dnsTarget, ttl)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("runtime.device.app.dns.add")

            Text(FiliusLocalization.t("runtime.field.resolveHostname"))
                .font(.caption.weight(.semibold))
            Picker(FiliusLocalization.t("runtime.dns.lookupType"), selection: $dnsLookupRecordType) {
                ForEach(TopologyDNSRecordType.allCases, id: \.self) { type in
                    Text(type.rawValue).tag(type)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("runtime.device.app.dns.lookupType")

            TextField(FiliusLocalization.t("runtime.field.resolveHostname"), text: $dnsLookupHostname)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("runtime.device.app.dns.lookupHost")

            Button(FiliusLocalization.t("ui.ac7f958cc028")) {
                onDNSResolveTypedRecord(dnsLookupHostname, dnsLookupRecordType)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("runtime.device.app.dns.resolve")

            if dnsServiceRecords.isEmpty {
                Text(FiliusLocalization.t("ui.76d7149eb0f6"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("runtime.device.app.dns.records.empty")
            } else {
                ForEach(dnsServiceRecords, id: \.self) { record in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(record.name.absoluteString) \(record.type.rawValue) \(record.ttlSeconds) \(record.target)")
                            .font(.caption.monospaced())
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button(role: .destructive) {
                            onDNSRemoveTypedRecord(record)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.bordered)
                        .accessibilityLabel(FiliusLocalization.t("ui.27ce64c41ff2"))
                    }
                    .accessibilityIdentifier("runtime.device.app.dns.record.\(record.name.rawValue).\(record.type.rawValue).\(record.target)")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.device.app.dns.shell")
    }

    var dhcpServiceShell: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(FiliusLocalization.t("ui.d0284a352f15"))
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("runtime.device.app.dhcp.title")

            Text(FiliusLocalization.t("ui.9e3ed80b507e"))
                .font(.caption)
                .foregroundStyle(.secondary)

            Button(FiliusLocalization.t("ui.713eb4ed21ce")) {
                isDHCPConfigurationPresented = true
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("runtime.device.app.dhcp.configure")

            Text(dhcpLeaseSummary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("runtime.device.app.dhcp.status")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.device.app.dhcp.shell")
    }

    var webServerShell: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(FiliusLocalization.t("ui.a030328790b9"))
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("runtime.device.app.web.title")

            TextField(FiliusLocalization.t("runtime.field.port"), text: $webPort)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.numberPad)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("runtime.device.app.web.port")
            TextField(FiliusLocalization.t("runtime.web.documentRoot"), text: $webDocumentRoot)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("runtime.device.app.web.document-root")

            HStack(spacing: 8) {
                Button(FiliusLocalization.t("runtime.web.saveConfiguration")) {
                    saveWebServerConfiguration()
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("runtime.device.app.web.save")
                Button(FiliusLocalization.t("ui.952f375412e8")) { onWebStart(webPort) }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("runtime.device.app.web.start")
                Button(FiliusLocalization.t("ui.9e253470c876")) { onWebStop() }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("runtime.device.app.web.stop")
                Button(FiliusLocalization.t("runtime.web.restartAction")) { onWebRestart(webPort) }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("runtime.device.app.web.restart")
            }

            Text(FiliusLocalization.t("runtime.web.virtualHosts"))
                .font(.caption.weight(.semibold))
            TextField(FiliusLocalization.t("runtime.web.virtualHostID"), text: $virtualHostID)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("runtime.device.app.web.virtual-host.id")
            TextField(FiliusLocalization.t("runtime.web.virtualHostName"), text: $virtualHostHostname)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("runtime.device.app.web.virtual-host.hostname")
            HStack(spacing: 8) {
                TextField(FiliusLocalization.t("runtime.web.virtualHostPort"), text: $virtualHostPort)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("runtime.device.app.web.virtual-host.port")
                TextField(FiliusLocalization.t("runtime.web.virtualHostRoot"), text: $virtualHostDocumentRoot)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("runtime.device.app.web.virtual-host.root")
            }
            Toggle(FiliusLocalization.t("runtime.web.virtualHostEnabled"), isOn: $virtualHostEnabled)
                .accessibilityIdentifier("runtime.device.app.web.virtual-host.enabled")
            HStack(spacing: 8) {
                Button(FiliusLocalization.t("runtime.web.virtualHostSave")) { saveVirtualHost() }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("runtime.device.app.web.virtual-host.save")
                Button(FiliusLocalization.t("ui.8955ab6bc1d4")) { clearVirtualHostEditor() }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("runtime.device.app.web.virtual-host.new")
                if webServerConfiguration.virtualHostConfiguration != nil {
                    Button(FiliusLocalization.t("runtime.web.virtualHostClear")) {
                        onSaveWebServerConfiguration(
                            TopologyRuntimeWebServerConfiguration(
                                port: Int(webPort) ?? webServerConfiguration.port,
                                documentRoot: webDocumentRoot,
                                virtualHostConfiguration: nil
                            )
                        )
                        selectedVirtualHostID = nil
                        selectedDefaultVirtualHostID = nil
                        clearVirtualHostEditor()
                        webConfigurationError = nil
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("runtime.device.app.web.virtual-host.clear")
                }
            }
            if let configuration = webServerConfiguration.virtualHostConfiguration {
                Picker(
                    FiliusLocalization.t("runtime.web.virtualHostDefault"),
                    selection: Binding(
                        get: { selectedDefaultVirtualHostID ?? configuration.defaultHostID },
                        set: { setDefaultVirtualHost($0) }
                    )
                ) {
                    ForEach(configuration.hosts.filter(\.isEnabled)) { host in
                        Text(host.id).tag(host.id)
                    }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("runtime.device.app.web.virtual-host.default")

                ForEach(configuration.hosts) { host in
                    HStack {
                        Button { selectVirtualHost(host) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(host.id) · \(host.authority.hostname)\(host.authority.port.map { ":\($0)" } ?? "")")
                                    .font(.caption.monospaced())
                                Text(host.documentRoot)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("runtime.device.app.web.virtual-host.edit.\(host.id)")
                        if host.id == configuration.defaultHostID {
                            Text(FiliusLocalization.t("runtime.web.virtualHostDefault"))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Button(role: .destructive) { removeVirtualHost(host) } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("runtime.device.app.web.virtual-host.delete.\(host.id)")
                    }
                    .padding(6)
                    .background(
                        selectedVirtualHostID == host.id ? Color.accentColor.opacity(0.12) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 6)
                    )
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("runtime.device.app.web.virtual-host.\(host.id)")
                }
            }
            if let webConfigurationError {
                Text(webConfigurationError)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("runtime.device.app.web.error")
            }

            Text(webServerSummary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("runtime.device.app.web.status")

            if !webServerRequestLogs.isEmpty {
                Text(FiliusLocalization.t("runtime.web.requestLog"))
                    .font(.caption.weight(.semibold))
                ForEach(webServerRequestLogs.suffix(8)) { entry in
                    Text("\(entry.method) \(entry.path) → \(entry.statusCode) (\(entry.remoteIPAddress))")
                        .font(.caption2.monospaced())
                        .accessibilityIdentifier("runtime.device.app.web.log.\(entry.id)")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.device.app.web.shell")
    }

    func saveWebServerConfiguration() {
        guard let port = Int(webPort), (1...65_535).contains(port) else {
            webConfigurationError = FiliusLocalization.t("runtime.web.invalidPort")
            return
        }
        let configuration = TopologyRuntimeWebServerConfiguration(
            port: port,
            documentRoot: webDocumentRoot,
            virtualHostConfiguration: webServerConfiguration.virtualHostConfiguration
        )
        do {
            try configuration.validate()
        } catch {
            webConfigurationError = error.localizedDescription
            return
        }
        onSaveWebServerConfiguration(configuration)
        webConfigurationError = nil
    }

    func saveVirtualHost() {
        guard let port = virtualHostPort.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? nil
            : UInt16(virtualHostPort),
            virtualHostPort.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || port != 0,
            !virtualHostID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            !virtualHostHostname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            webConfigurationError = FiliusLocalization.t("runtime.web.invalidVirtualHost")
            return
        }
        guard let host = try? TopologyRuntimeWebVirtualHost(
            id: virtualHostID,
            hostname: virtualHostHostname,
            port: port,
            documentRoot: virtualHostDocumentRoot,
            isEnabled: virtualHostEnabled
        ) else {
            webConfigurationError = FiliusLocalization.t("runtime.web.invalidVirtualHost")
            return
        }
        let configuration: TopologyRuntimeWebVirtualHostConfiguration
        do {
            configuration = try TopologyRuntimeVirtualHostEditor.saving(
                host,
                selectedHostID: selectedVirtualHostID,
                selectedDefaultHostID: selectedDefaultVirtualHostID,
                in: webServerConfiguration.virtualHostConfiguration
            )
        } catch {
            webConfigurationError = error.localizedDescription
            return
        }
        guard let webPortValue = Int(webPort), (1...65_535).contains(webPortValue) else {
            webConfigurationError = FiliusLocalization.t("runtime.web.invalidPort")
            return
        }
        onSaveWebServerConfiguration(
            TopologyRuntimeWebServerConfiguration(
                port: webPortValue,
                documentRoot: webDocumentRoot,
                virtualHostConfiguration: configuration
            )
        )
        selectedVirtualHostID = host.id
        selectedDefaultVirtualHostID = configuration.defaultHostID
        webConfigurationError = nil
    }

    func selectVirtualHost(_ host: TopologyRuntimeWebVirtualHost) {
        selectedVirtualHostID = host.id
        virtualHostID = host.id
        virtualHostHostname = host.authority.hostname
        virtualHostPort = host.authority.port.map(String.init) ?? ""
        virtualHostDocumentRoot = host.documentRoot
        virtualHostEnabled = host.isEnabled
        webConfigurationError = nil
    }

    func clearVirtualHostEditor() {
        selectedVirtualHostID = nil
        virtualHostID = ""
        virtualHostHostname = ""
        virtualHostPort = ""
        virtualHostDocumentRoot = webDocumentRoot
        virtualHostEnabled = true
        webConfigurationError = nil
    }

    func setDefaultVirtualHost(_ hostID: String) {
        guard let existing = webServerConfiguration.virtualHostConfiguration,
              existing.hosts.contains(where: { $0.id == hostID && $0.isEnabled }),
              let configuration = try? TopologyRuntimeWebVirtualHostConfiguration(
                hosts: existing.hosts,
                defaultHostID: hostID
              )
        else {
            webConfigurationError = FiliusLocalization.t("runtime.web.invalidVirtualHost")
            return
        }
        onSaveWebServerConfiguration(
            TopologyRuntimeWebServerConfiguration(
                port: Int(webPort) ?? webServerConfiguration.port,
                documentRoot: webDocumentRoot,
                virtualHostConfiguration: configuration
            )
        )
        selectedDefaultVirtualHostID = hostID
        webConfigurationError = nil
    }

    func removeVirtualHost(_ host: TopologyRuntimeWebVirtualHost) {
        guard let existing = webServerConfiguration.virtualHostConfiguration else { return }
        let configuration: TopologyRuntimeWebVirtualHostConfiguration?
        do {
            configuration = try TopologyRuntimeVirtualHostEditor.removing(
                hostID: host.id,
                from: existing
            )
        } catch {
            webConfigurationError = error.localizedDescription
            return
        }
        onSaveWebServerConfiguration(
            TopologyRuntimeWebServerConfiguration(
                port: Int(webPort) ?? webServerConfiguration.port,
                documentRoot: webDocumentRoot,
                virtualHostConfiguration: configuration
            )
        )
        selectedDefaultVirtualHostID = configuration?.defaultHostID
        if selectedVirtualHostID == host.id {
            clearVirtualHostEditor()
        }
    }

    var webBrowserShell: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(FiliusLocalization.t("runtime.app.webBrowser"))
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("runtime.device.app.browser.title")
            TextField(FiliusLocalization.t("runtime.browser.addressPrompt"), text: $browserAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .onSubmit { onWebBrowserNavigate(browserAddress) }
                .accessibilityIdentifier("runtime.device.app.browser.address")
            HStack(spacing: 8) {
                Button(FiliusLocalization.t("runtime.browser.go")) { onWebBrowserNavigate(browserAddress) }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("runtime.device.app.browser.go")
                Button(FiliusLocalization.t("runtime.browser.back")) { onWebBrowserBack() }
                    .buttonStyle(.bordered)
                    .disabled(!(webBrowserState?.canNavigateBack ?? false))
                    .accessibilityIdentifier("runtime.device.app.browser.back")
                Button(FiliusLocalization.t("runtime.browser.forward")) { onWebBrowserForward() }
                    .buttonStyle(.bordered)
                    .disabled(!(webBrowserState?.canNavigateForward ?? false))
                    .accessibilityIdentifier("runtime.device.app.browser.forward")
                Button(FiliusLocalization.t("runtime.browser.clear")) { onWebBrowserReset() }
                    .buttonStyle(.bordered)
            }
            if let webBrowserState {
                Text(webBrowserState.statusCode.map { FiliusLocalization.t("runtime.browser.httpStatus", $0, webBrowserState.contentType ?? "") } ?? (webBrowserState.connectionState == .loading ? FiliusLocalization.t("runtime.browser.loading") : FiliusLocalization.t("runtime.browser.idle")))
                    .font(.caption.weight(.semibold))
                    .accessibilityIdentifier("runtime.device.app.browser.status")
                if let errorMessage = webBrowserState.errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("runtime.device.app.browser.error")
                }
                webBrowserBody(webBrowserState)
                .frame(minHeight: 100, maxHeight: 220)
                .background(Color(uiColor: .systemBackground))
                .clipShape(.rect(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                }
                .accessibilityIdentifier("runtime.device.app.browser.body")
                if !webBrowserState.history.isEmpty {
                    Text(FiliusLocalization.t("runtime.browser.history", webBrowserState.history.map(\.address).joined(separator: " → ")))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.device.app.browser.shell")
        .onChange(of: webBrowserState?.address) { _, newAddress in
            browserAddress = newAddress ?? ""
        }
    }

    @ViewBuilder
    func webBrowserBody(_ state: TopologyRuntimeWebBrowserState) -> some View {
        if state.body.isEmpty {
            ScrollView {
                Text(FiliusLocalization.t("runtime.browser.emptyResponse"))
                    .font(.caption.monospaced())
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
        } else if state.shouldRenderBodyAsHTML {
            RuntimeHTMLWebView(
                html: state.body,
                currentAddress: state.address,
                onSimulatedRequest: handleSimulatedBrowserRequest
            )
        } else {
            ScrollView {
                Text(state.body)
                    .font(.caption.monospaced())
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
        }
    }

    func handleSimulatedBrowserRequest(_ request: TopologyRuntimeWebBrowserRequest) {
        guard let encodedAddress = request.encodedNavigationAddress else {
            browserAddress = request.address
            return
        }
        onWebBrowserNavigate(encodedAddress)
    }

    var echoServerShell: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(FiliusLocalization.t("ui.28af9abb91ad"))
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("runtime.device.app.echo.title")

            TextField(FiliusLocalization.t("runtime.field.port"), text: $echoPort)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.numberPad)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("runtime.device.app.echo.port")

            HStack(spacing: 8) {
                Button(FiliusLocalization.t("ui.952f375412e8")) {
                    onEchoStart(echoPort)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("runtime.device.app.echo.start")

                Button(FiliusLocalization.t("ui.9e253470c876")) {
                    onEchoStop()
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("runtime.device.app.echo.stop")
            }

            Text(echoServerSummary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("runtime.device.app.echo.status")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.device.app.echo.shell")
    }

    var simpleClientShell: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(FiliusLocalization.t("ui.8b3d693eaaf5"))
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("runtime.device.app.simple-client.title")

            Picker(FiliusLocalization.t("ui.1ed77c3f7ffc"), selection: $simpleClientProtocol) {
                ForEach(TopologyRuntimeTransportProtocol.allCases, id: \.self) { protocolKind in
                    Text(protocolKind.displayName).tag(protocolKind)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("runtime.device.app.simple-client.protocol")

            TextField(FiliusLocalization.t("runtime.field.destinationIPv4"), text: $simpleClientDestination)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("runtime.device.app.simple-client.destination")

            TextField(FiliusLocalization.t("runtime.field.port"), text: $simpleClientPort)
                .keyboardType(.numberPad)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("runtime.device.app.simple-client.port")

            HStack(spacing: 8) {
                Button(FiliusLocalization.t("ui.b65463cb6a42")) {
                    onSimpleClientConnect(simpleClientDestination, simpleClientPort, simpleClientProtocol)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("runtime.device.app.simple-client.connect")

                Button(FiliusLocalization.t("ui.ed28e0686e12")) {
                    onSimpleClientDisconnect()
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("runtime.device.app.simple-client.disconnect")
            }

            TextField(FiliusLocalization.t("runtime.field.message"), text: $simpleClientMessage)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("runtime.device.app.simple-client.message")

            Button(FiliusLocalization.t("ui.9bc2575c3930")) {
                onSimpleClientSend(simpleClientMessage)
                simpleClientMessage = ""
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("runtime.device.app.simple-client.send")

            if let simpleClientState {
                Text(FiliusLocalization.t("runtime.status", simpleClientState.connectionState.rawValue, simpleClientState.destinationIPAddress, simpleClientState.destinationPort))
                    .font(.caption)
                    .accessibilityIdentifier("runtime.device.app.simple-client.status")
                ForEach(simpleClientState.logs.suffix(12)) { entry in
                    Text(FiliusLocalization.t("runtime.simpleClientEntry", entry.direction, entry.message))
                        .font(.caption.monospaced())
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("runtime.device.app.simple-client.log.\(entry.id)")
                }
            } else {
                Text(FiliusLocalization.t("ui.771e05f27b99"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("runtime.device.app.simple-client.status")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.device.app.simple-client.shell")
    }

    var dhcpLeaseSummary: String {
        guard let dhcpLease else {
            return FiliusLocalization.t("runtime.dhcp.noLease")
        }

        return FiliusLocalization.t("runtime.dhcp.activeLease", dhcpLease.ipAddress, dhcpLease.subnetMask)
    }

    var webServerSummary: String {
        guard let webServerState else {
            return FiliusLocalization.t("runtime.web.stopped")
        }

        return FiliusLocalization.t("runtime.web.running", webServerState.port)
    }

    var echoServerSummary: String {
        guard let echoServerState else {
            return FiliusLocalization.t("runtime.echo.stopped")
        }

        return FiliusLocalization.t("runtime.echo.running", echoServerState.port)
    }

    var textEditorStatus: String {
        FiliusLocalization.t(
            "runtime.textEditor.draftStatus",
            (textEditorSelection ?? "").ifEmpty(FiliusLocalization.t("ui.fallback.none")),
            textEditorDraftInput.count
        )
    }
}
