import SwiftUI
import UIKit
import WebKit

extension TopologyRuntimeDeviceSheet {
    var runtimeHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(FiliusLocalization.t("runtime.device", deviceTitle))
                .font(.headline)
                .accessibilityIdentifier("runtime.device.sheet.title")

            Text(FiliusLocalization.t("runtime.nodeID", nodeID.uuidString))
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .accessibilityIdentifier("runtime.device.sheet.nodeID")
        }
    }

    var installedProtocolDefinitions: [TopologyProtocolApplicationDefinition] {
        guard protocolApplicationsEnabled else { return [] }
        return protocolApplicationDefinitions
            .filter { installedProtocolApplicationIDs.contains($0.id) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var installedApplicationNames: [String] {
        (installedPrograms.map(\.desktopName) + installedProtocolDefinitions.map(\.name)).sorted()
    }

    var isRuntimeDesktopVisible: Bool {
        if case .desktop = runtimeWorkspaceDestination { return true }
        return false
    }

    var runtimeDesktopWorkspaceSection: some View {
        GeometryReader { proxy in
            let compact = proxy.size.width < 720
            let horizontalWindowInset: CGFloat = compact ? 6 : 14
            let verticalWindowInset: CGFloat = compact ? 54 : 58

            ZStack(alignment: .topLeading) {
                RuntimeDesktopBackgroundView()

                if isRuntimeDesktopVisible {
                    runtimeDesktopIconGrid
                        .padding(.top, compact ? 66 : 76)
                        .padding(.horizontal, compact ? 12 : 18)
                        .padding(.bottom, 78)
                        .transition(.opacity)
                }

                if !isRuntimeDesktopVisible {
                    runtimeDesktopWorkspaceContent
                        .padding(.horizontal, horizontalWindowInset)
                        .padding(.top, verticalWindowInset)
                        .padding(.bottom, 72)
                        .transition(.scale(scale: 0.985).combined(with: .opacity))
                        .zIndex(2)
                }

                runtimeDesktopDeviceBar
                    .padding(10)
                    .zIndex(3)

                if isRuntimeDesktopVisible && !isRuntimeNetworkInfoExpanded {
                    desktopCommandHintSection
                        .frame(maxWidth: compact ? 300 : 380)
                        .padding(.leading, 12)
                        .padding(.bottom, 72)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .zIndex(3)
                }

                if isRuntimeDesktopVisible && isRuntimeNetworkInfoExpanded {
                    runtimeNetworkInfoPanel
                        .frame(maxWidth: compact ? 330 : 390)
                        .padding(.trailing, 12)
                        .padding(.bottom, 72)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .zIndex(4)
                }

                runtimeDesktopTaskbar
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .zIndex(5)
            }
            .animation(.snappy(duration: 0.24), value: runtimeWorkspaceAnimationKey)
            .animation(.snappy(duration: 0.2), value: isRuntimeNetworkInfoExpanded)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(0.34), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.2), radius: 12, y: 5)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.device.desktop")
    }

    var runtimeWorkspaceAnimationKey: Int {
        switch runtimeWorkspaceDestination {
        case .desktop:
            return 0
        case .softwareManager:
            return 1
        case let .runtimeProgram(program):
            return 100 + (TopologyRuntimeInstallableProgram.allCases.firstIndex(of: program) ?? 0)
        case let .protocolApplication(definition):
            return 1_000 + (protocolApplicationDefinitions.firstIndex(where: { $0.id == definition.id }) ?? 0)
        }
    }

    var runtimeDesktopDeviceBar: some View {
        HStack(spacing: 10) {
            Image(systemName: nodeKind == .notebook ? "laptopcomputer" : "desktopcomputer")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(Color.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                Text(FiliusLocalization.t("runtime.device", deviceTitle))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("runtime.device.sheet.title")

                Text(FiliusLocalization.t("runtime.nodeID", nodeID.uuidString))
                    .font(.caption2.monospaced())
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("runtime.device.sheet.nodeID")
            }

            Spacer(minLength: 8)

            Text(runtimeNetworkStatusLabel)
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(1)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(Color.black.opacity(0.28), in: Circle())
            }
            .buttonStyle(RuntimeDesktopIconButtonStyle())
            .accessibilityLabel(FiliusLocalization.t("ui.e9b450d14bc2"))
            .accessibilityIdentifier("runtime.device.close")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.workspace.deviceBar")
    }

    @ViewBuilder
    var runtimeDesktopWorkspaceContent: some View {
        switch runtimeWorkspaceDestination {
        case .desktop:
            EmptyView()

        case .softwareManager:
            runtimeApplicationWindow {
                runtimeApplicationChrome(
                    title: FiliusLocalization.t("softwareManager.title"),
                    systemImage: "shippingbox",
                    status: nil,
                    onBack: { installerExpanded = false }
                )
            } content: {
                installerSection
            }

        case let .runtimeProgram(program):
            if program == .commandPrompt {
                runtimeCommandPromptWindow
            } else {
                runtimeApplicationWindow {
                    runtimeApplicationChrome(
                        title: program.desktopName,
                        program: program,
                        status: runtimeServiceStatus(for: program),
                        backIdentifier: "runtime.device.app.close",
                        onBack: onCloseProgram
                    )
                } content: {
                    appShellSection(for: program)
                }
            }

        case let .protocolApplication(definition):
            runtimeApplicationWindow {
                runtimeApplicationChrome(
                    title: definition.name,
                    systemImage: "network",
                    status: protocolServiceStatus(for: definition),
                    onBack: onCloseProtocolApplication
                )
            } content: {
                protocolApplicationShell(definition: definition)
            }
        }
    }

    var runtimeDesktopIconGrid: some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 14)], alignment: .leading, spacing: 12) {
                ForEach(TopologyRuntimeInstallableProgram.allCases.filter { installedPrograms.contains($0) }, id: \.self) { program in
                    Button {
                        onLaunchProgram(program)
                    } label: {
                        RuntimeDesktopProgramIcon(program: program)
                    }
                    .buttonStyle(RuntimeDesktopIconButtonStyle())
                    .accessibilityIdentifier("runtime.device.launch.\(program.rawValue)")
                }
                ForEach(installedProtocolDefinitions) { definition in
                    Button {
                        onLaunchProtocolApplication(definition.id)
                    } label: {
                        RuntimeDesktopProtocolApplicationIcon(definition: definition)
                    }
                    .buttonStyle(RuntimeDesktopIconButtonStyle())
                    .accessibilityIdentifier("runtime.device.launch.protocol.\(definition.id.uuidString)")
                }
                RuntimeDesktopInstallerIcon(isExpanded: installerExpanded) {
                    installerExpanded.toggle()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(FiliusLocalization.t(
                "runtime.installed",
                installedApplicationNames.joined(separator: ", ").ifEmpty(FiliusLocalization.t("ui.fallback.none"))
            ))
            .font(.caption)
            .foregroundStyle(.white.opacity(0.82))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.black.opacity(0.2), in: Capsule())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    func runtimeApplicationWindow<Chrome: View, Content: View>(
        @ViewBuilder chrome: () -> Chrome,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(spacing: 0) {
            chrome()
                .padding(8)
                .background(Color(uiColor: .secondarySystemBackground))

            Divider()

            ScrollView {
                content()
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .accessibilityIdentifier("runtime.workspace.contentScroll")
            .scrollIndicators(.visible)
            .background(Color(uiColor: .systemBackground))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(uiColor: .systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.72), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.36), radius: 22, y: 12)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.workspace.window")
    }

    var runtimeCommandPromptWindow: some View {
        VStack(spacing: 0) {
            runtimeCommandPromptChrome
            commandPromptShell
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.white.opacity(0.32), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.48), radius: 20, y: 10)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.workspace.window")
    }

    var runtimeCommandPromptChrome: some View {
        HStack(spacing: 9) {
            Image(systemName: "terminal.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.white.opacity(0.92))

            VStack(alignment: .leading, spacing: 1) {
                Text(FiliusLocalization.t("runtime.cmd.windowTitle"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .accessibilityIdentifier("runtime.workspace.title")

                Text(terminalPrompt)
                    .font(.caption2.monospaced())
                    .foregroundStyle(Color.white.opacity(0.62))
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Button(action: onCloseProgram) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 28)
                    .background(Color.red.opacity(0.78), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
            .buttonStyle(RuntimeDesktopIconButtonStyle())
            .accessibilityLabel(FiliusLocalization.t("runtime.workspace.backToDesktop"))
            .accessibilityIdentifier("runtime.device.app.close")
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .padding(.vertical, 7)
        .background(Color(red: 0.105, green: 0.105, blue: 0.12))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.workspace.chrome")
    }

    var commandPromptShell: some View {
        VStack(spacing: 0) {
            ScrollViewReader { reader in
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        Text(FiliusLocalization.t("runtime.cmd.banner"))
                            .fontWeight(.semibold)
                        Text(String(repeating: "=", count: 74))
                        Text(FiliusLocalization.t("runtime.cmd.helpHint"))
                            .accessibilityLabel(
                                "\(TopologyRuntimeCommandCatalog.helpSummary) \(TopologyRuntimeCommandCatalog.substitutionBoundarySummary)"
                            )
                            .accessibilityIdentifier("runtime.device.command.help")
                        Text("")

                        ForEach(Array(consoleEntries.enumerated()), id: \.offset) { index, line in
                            Text(line)
                                .accessibilityIdentifier("runtime.device.console.line.\(index)")
                        }

                        Color.clear
                            .frame(width: 1, height: 1)
                            .id("runtime.command.bottom")
                    }
                    .font(.system(size: 15, weight: .regular, design: .monospaced))
                    .foregroundStyle(Color(red: 0.88, green: 0.88, blue: 0.88))
                    .textSelection(.enabled)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .scrollIndicators(.visible)
                .accessibilityIdentifier("runtime.device.console.list")
                .onAppear {
                    reader.scrollTo("runtime.command.bottom", anchor: .bottom)
                }
                .onChange(of: consoleEntries.count) {
                    withAnimation(.easeOut(duration: 0.12)) {
                        reader.scrollTo("runtime.command.bottom", anchor: .bottom)
                    }
                }
            }

            Rectangle()
                .fill(Color.white.opacity(0.18))
                .frame(height: 1)

            HStack(alignment: .center, spacing: 6) {
                Text(terminalPrompt)
                    .font(.system(size: 16, weight: .regular, design: .monospaced))
                    .foregroundStyle(Color(red: 0.88, green: 0.88, blue: 0.88))
                    .lineLimit(1)
                    .accessibilityIdentifier("runtime.device.command.prompt")

                TextField(
                    "",
                    text: $command,
                    prompt: Text(FiliusLocalization.t("runtime.field.commandPrompt"))
                        .foregroundStyle(Color.white.opacity(0.28))
                )
                    .font(.system(size: 16, weight: .regular, design: .monospaced))
                    .foregroundStyle(Color(red: 0.93, green: 0.93, blue: 0.93))
                    .tint(Color(red: 0.35, green: 0.95, blue: 0.48))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.return)
                    .textFieldStyle(.plain)
                    .onSubmit(executeTerminalCommand)
                    .accessibilityIdentifier("runtime.device.command")

                if isCommandRunning {
                    Button(action: onInterruptCommand) {
                        Image(systemName: "xmark.octagon")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color(red: 0.85, green: 0.85, blue: 0.85))
                            .frame(width: 38, height: 32)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                    .buttonStyle(RuntimeDesktopIconButtonStyle())
                    .keyboardShortcut("c", modifiers: .control)
                    .accessibilityLabel(FiliusLocalization.t("runtime.command.stop"))
                    .accessibilityIdentifier("runtime.device.command.stop")
                }

                Button(action: executeTerminalCommand) {
                    Image(systemName: "arrow.turn.down.left")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(red: 0.35, green: 0.95, blue: 0.48))
                        .frame(width: 38, height: 32)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(RuntimeDesktopIconButtonStyle())
                .accessibilityLabel(FiliusLocalization.t("ui.6ea36ce8d494"))
                .accessibilityIdentifier("runtime.device.execute")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.black)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.device.appShell.commandPrompt")
    }

    var terminalPrompt: String {
        "\(terminalWorkingDirectory.ifEmpty("/"))>"
    }

    func executeTerminalCommand() {
        let submittedCommand = command
        onExecuteCommand(submittedCommand)
        command = ""
    }

    var runtimeDesktopTaskbar: some View {
        HStack(spacing: 8) {
            Button(action: returnToRuntimeDesktop) {
                Label(FiliusLocalization.t("runtime.workspace.applications"), systemImage: "square.grid.2x2.fill")
            }
            .buttonStyle(.borderedProminent)
            .tint(isRuntimeDesktopVisible ? Color.gray : Color.accentColor)
            .accessibilityIdentifier("runtime.workspace.applications")

            packetExchangeDestinationLink

            Spacer(minLength: 6)

            Button {
                isRuntimeNetworkInfoExpanded.toggle()
            } label: {
                Label(runtimeNetworkStatusLabel, systemImage: "network")
                    .lineLimit(1)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("runtime.workspace.network")
        }
        .padding(7)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(0.28), lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.workspace.taskbar")
    }

    var packetExchangeDestinationLink: some View {
        NavigationLink {
            TopologyPacketExchangeDestination(
                tabs: packetCaptureTabs,
                rows: packetMessageRows,
                packetLayerPath: packetLayerPath,
                onReset: onResetPacketCapture,
                onExport: onExportPacketCapture
            )
        } label: {
            Label(FiliusLocalization.t("ui.69c4593fb91f"), systemImage: "arrow.left.arrow.right")
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier("runtime.device.packet-exchange.show")
    }

    var runtimeNetworkStatusLabel: String {
        let ipAddress = configuration?.ipAddress.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return ipAddress.isEmpty || ipAddress == "0.0.0.0"
            ? FiliusLocalization.t("runtime.workspace.network")
            : ipAddress
    }

    var runtimeNetworkInfoPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(FiliusLocalization.t("runtime.workspace.networkInformation"), systemImage: "network")
                .font(.subheadline.weight(.semibold))

            LabeledContent(
                FiliusLocalization.t("editor.field.ipAddress"),
                value: configuration?.ipAddress.ifEmpty("—") ?? "—"
            )
            .accessibilityIdentifier("runtime.workspace.network.ip")
            LabeledContent(
                FiliusLocalization.t("editor.field.subnetMask"),
                value: configuration?.subnetMask.ifEmpty("—") ?? "—"
            )
            .accessibilityIdentifier("runtime.workspace.network.subnet")
            LabeledContent(
                FiliusLocalization.t("editor.field.gatewayOptional"),
                value: configuration?.defaultGateway.ifEmpty("—") ?? "—"
            )
            .accessibilityIdentifier("runtime.workspace.network.gateway")

            Text(FiliusLocalization.t("runtime.workspace.networkConfiguredInDesign"))
                .font(.caption)
                .foregroundStyle(.secondary)

            Divider()

            dhcpControlsSection
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.workspace.network.info")
    }

    /// Opens the Software app even while another app window is open.
    func openSoftwareStore() {
        returnToRuntimeDesktop()
        installerExpanded = true
    }

    func returnToRuntimeDesktop() {
        isRuntimeNetworkInfoExpanded = false
        switch runtimeWorkspaceDestination {
        case .desktop:
            break
        case .softwareManager:
            installerExpanded = false
        case .runtimeProgram:
            onCloseProgram()
        case .protocolApplication:
            onCloseProtocolApplication()
        }
    }
}

// MARK: - Redesign Phase 4: Mac-style desktop (Figma R3)

/// One app window at a time, like `runtimeWorkspaceDestination`. Every control
/// calls the same handlers as the classic desktop and keeps its identifiers.
extension TopologyRuntimeDeviceSheet {
    var modernDesktopSection: some View {
        VStack(spacing: 0) {
            modernDesktopHeader
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            modernMenuBar
            ZStack(alignment: .top) {
                if isRuntimeDesktopVisible {
                    modernDesktopSurface
                        .transition(.opacity)
                } else {
                    modernAppWindow
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .transition(.scale(scale: 0.985).combined(with: .opacity))
                }
                if isRuntimeNetworkInfoExpanded {
                    runtimeNetworkInfoPanel
                        .frame(maxWidth: 390)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .topTrailing)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .zIndex(2)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            modernDock
                .padding(.bottom, 12)
        }
        .background {
            LinearGradient(
                colors: [Color(hex: 0x172140), Color(hex: 0x293D73), Color(hex: 0x8F2E3D)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .animation(.snappy(duration: 0.24), value: runtimeWorkspaceAnimationKey)
        .animation(.snappy(duration: 0.2), value: isRuntimeNetworkInfoExpanded)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.device.desktop")
    }

    // Header: device chip, Desktop / Data exchange / Network, Close.
    private var modernDesktopHeader: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                modernDeviceChip(showsAddress: true)
                Spacer(minLength: 8)
                modernHeaderTabs
                Spacer(minLength: 8)
                modernDockButton
                modernCloseButton
            }
            // Narrow window: the tabs move to a second row.
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    // The name stays readable; the Network tab shows the address as well.
                    ViewThatFits(in: .horizontal) {
                        modernDeviceChip(showsAddress: true)
                        modernDeviceChip(showsAddress: false)
                    }
                    Spacer(minLength: 8)
                    modernDockButton
                    modernCloseButton
                }
                ScrollView(.horizontal, showsIndicators: false) { modernHeaderTabs }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .foregroundStyle(.white)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.workspace.deviceBar")
    }

    private func modernDeviceChip(showsAddress: Bool) -> some View {
            HStack(spacing: 10) {
                Image(systemName: nodeKind == .notebook ? "laptopcomputer" : "desktopcomputer")
                    .font(.subheadline)
                    .frame(width: 28, height: 28)
                    .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(deviceTitle)
                    .font(.headline)
                    .lineLimit(1)
                    .accessibilityIdentifier("runtime.device.sheet.title")
                if showsAddress {
                    HStack(spacing: 5) {
                        Circle().fill(Color(hex: 0x4ADE80)).frame(width: 7, height: 7)
                        Text(runtimeNetworkStatusLabel).font(.caption.monospaced()).fixedSize()
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .modernDesktopGlass(cornerRadius: 18)
    }

    private var modernHeaderTabs: some View {
            HStack(spacing: 2) {
                modernHeaderTab(FiliusLocalization.t("desktop.tab.desktop"), symbol: "menubar.dock.rectangle",
                                selected: isRuntimeDesktopVisible && !isRuntimeNetworkInfoExpanded,
                                action: returnToRuntimeDesktop)
                    .accessibilityIdentifier("runtime.workspace.applications")
                NavigationLink {
                    packetExchangeDestination
                } label: {
                    modernHeaderTabLabel(FiliusLocalization.t("ui.69c4593fb91f"), symbol: "waveform.path.ecg", selected: false)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("runtime.device.packet-exchange.show")
                modernHeaderTab(FiliusLocalization.t("runtime.workspace.network"), symbol: "globe",
                                selected: isRuntimeNetworkInfoExpanded) {
                    isRuntimeNetworkInfoExpanded.toggle()
                }
                .accessibilityIdentifier("runtime.workspace.network")
            }
            .padding(3)
            .modernDesktopGlass(cornerRadius: 16)
    }

    /// Puts the computer beside the network so the lens stays visible while you work.
    @ViewBuilder
    private var modernDockButton: some View {
        if let onToggleDock {
            Button(action: onToggleDock) {
                Image(systemName: runtimeDockButtonSymbol)
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 34, height: 34)
                    .modernDesktopGlass(cornerRadius: 17)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RuntimeDesktopIconButtonStyle())
            .accessibilityLabel(runtimeDockButtonTitle)
            .accessibilityIdentifier("runtime.device.dock")
        }
    }

    private var modernCloseButton: some View {
            Button(action: onClose) {
                Label(FiliusLocalization.t("ui.e9b450d14bc2"), systemImage: "xmark")
                    .font(.subheadline.weight(.semibold))
                    .fixedSize()
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .modernDesktopGlass(cornerRadius: 17)
            }
            .buttonStyle(RuntimeDesktopIconButtonStyle())
            .accessibilityIdentifier("runtime.device.close")
    }

    private func modernHeaderTab(_ title: String, symbol: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { modernHeaderTabLabel(title, symbol: symbol, selected: selected) }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func modernHeaderTabLabel(_ title: String, symbol: String, selected: Bool) -> some View {
        Label(title, systemImage: symbol)
            .font(.footnote.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(selected ? FiliusTheme.inkOnLight : .white)
            .background(selected ? Color.white : Color.clear, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }

    private var packetExchangeDestination: some View {
        TopologyPacketExchangeDestination(
            tabs: packetCaptureTabs,
            rows: packetMessageRows,
            packetLayerPath: packetLayerPath,
            onReset: onResetPacketCapture,
            onExport: onExportPacketCapture
        )
    }

    // Menu bar: the active app's name with only actions that already exist.
    private var modernActiveAppName: String {
        switch runtimeWorkspaceDestination {
        case .desktop: return FiliusLocalization.t("desktop.menu.finder")
        case .softwareManager: return FiliusLocalization.t("desktop.dock.software")
        case let .runtimeProgram(program): return program.desktopName
        case let .protocolApplication(definition): return definition.name
        }
    }

    private var isTerminalOpen: Bool {
        if case .runtimeProgram(.commandPrompt) = runtimeWorkspaceDestination { return true }
        return false
    }

    private var modernMenuBar: some View {
        HStack(spacing: 18) {
            Text("F")
                .font(.caption.weight(.bold))
                .frame(width: 18, height: 18)
                .background(FiliusTheme.brandRed, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .accessibilityHidden(true)
            Menu {
                if isTerminalOpen {
                    ForEach(["ping", "traceroute", "nslookup"], id: \.self) { word in
                        Button(FiliusLocalization.t("desktop.menu.run", word)) { command = "\(word) " }
                    }
                    Button(FiliusLocalization.t("desktop.menu.run", "ipconfig")) { runChip("ipconfig") }
                    Divider()
                }
                if !isRuntimeDesktopVisible {
                    Button(FiliusLocalization.t("desktop.menu.closeWindow"), action: returnToRuntimeDesktop)
                }
                Button(FiliusLocalization.t("desktop.menu.software"), action: openSoftwareStore)
            } label: {
                HStack(spacing: 4) {
                    Text(modernActiveAppName).font(.footnote.weight(.bold))
                    Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .padding(.vertical, -7)
            }
            .accessibilityIdentifier("runtime.desktop.menu.app")
            Spacer(minLength: 8)
            Image(systemName: "wifi").font(.caption).accessibilityHidden(true)
            // The IP gives way first in a narrow window; the Network tab shows it too.
            ViewThatFits(in: .horizontal) {
                Text(runtimeNetworkStatusLabel).font(.caption.monospaced()).lineLimit(1)
                Color.clear.frame(width: 0, height: 0)
            }
            .layoutPriority(-1)
            TimelineView(.everyMinute) { context in
                Text(context.date, format: .dateTime.weekday(.abbreviated).hour().minute())
                    .font(.footnote.weight(.medium))
                    .fixedSize()
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .frame(height: 30)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .background(Color.white.opacity(0.16))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.desktop.menuBar")
    }

    // Desktop: Network widget on the left, files from the virtual file system on the right.
    private var modernDesktopSurface: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top) {
                modernNetworkWidget
                Spacer(minLength: 16)
                modernDesktopFiles
            }
            // Narrow window: the Network tab shows the same values.
            HStack(alignment: .top) {
                Spacer(minLength: 0)
                modernDesktopFiles
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var modernNetworkWidget: some View {
        let rows: [(String, String)] = [
            ("IP", configuration?.ipAddress ?? ""),
            (FiliusLocalization.t("editor.field.subnetMask"), configuration?.subnetMask ?? ""),
            (FiliusLocalization.t("desktop.widget.gateway"), configuration?.defaultGateway ?? ""),
            ("DNS", configuration?.dnsServer ?? ""),
        ]
        return VStack(alignment: .leading, spacing: 8) {
            Text(FiliusLocalization.t("runtime.workspace.network").uppercased())
                .font(.caption2.weight(.bold))
                .tracking(0.6)
                .foregroundStyle(.white.opacity(0.7))
            ForEach(rows, id: \.0) { row in
                VStack(alignment: .leading, spacing: 1) {
                    Text(row.0).font(.caption).foregroundStyle(.white.opacity(0.7))
                    Text(row.1.ifEmpty("—")).font(.footnote.monospaced().weight(.medium)).foregroundStyle(.white)
                }
            }
        }
        .padding(16)
        .frame(width: 220, alignment: .leading)
        .modernDesktopGlass(cornerRadius: 24)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("runtime.desktop.networkWidget")
    }

    /// Files in /home plus the top-level folders, capped so the column fits.
    var modernDesktopFileEntries: [TopologyVirtualFileEntry] {
        let home = ((try? virtualFileSystem.entries(in: "/home")) ?? []).filter(\.content.isFile)
        let folders = ((try? virtualFileSystem.entries(in: "/")) ?? []).filter { $0.content.isDirectory && $0.name != "home" }
        return Array((home + folders).prefix(6))
    }

    private var modernDesktopFiles: some View {
        VStack(spacing: 14) {
            ForEach(modernDesktopFileEntries) { entry in
                Button { openDesktopFile(entry) } label: {
                    VStack(spacing: 4) {
                        Image(systemName: entry.content.isDirectory ? "folder.fill" : entry.content.isImage ? "photo" : "doc.text")
                            .font(.title3)
                            .foregroundStyle(entry.content.isDirectory ? Color.white : FiliusTheme.inkOnLight)
                            .frame(width: 48, height: 56)
                            .background(entry.content.isDirectory ? Color(hex: 0x38BDF8) : Color.white,
                                        in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .shadow(color: .black.opacity(0.25), radius: 4, y: 3)
                        Text(entry.name)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: 90)
                    }
                }
                .buttonStyle(RuntimeDesktopIconButtonStyle())
                .accessibilityIdentifier("runtime.desktop.file.\(entry.name)")
            }
        }
    }

    /// Opens a desktop file in the app that already shows it; without that app, the Software manager.
    func openDesktopFile(_ entry: TopologyVirtualFileEntry) {
        let program: TopologyRuntimeInstallableProgram = entry.content.isDirectory ? .fileExplorer
            : entry.content.isImage ? .imageViewer : .textEditor
        guard installedPrograms.contains(program) else {
            installerExpanded = true
            return
        }
        switch program {
        case .imageViewer: onImageViewerSelectImage(entry.path)
        case .textEditor: onTextEditorSelectFile(entry.path)
        default: onFileExplorerSelectEntry(entry.path)
        }
        onLaunchProgram(program)
    }

    // Window: traffic lights, centred title, the existing app content.
    private var modernAppWindow: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(modernActiveAppName)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
                    .accessibilityIdentifier("runtime.workspace.title")
                HStack(spacing: 8) {
                    Button(action: returnToRuntimeDesktop) {
                        Circle().fill(Color(hex: 0xFF5F57)).frame(width: 13, height: 13)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                            .padding(-7)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(FiliusLocalization.t("desktop.menu.closeWindow"))
                    .accessibilityIdentifier("runtime.device.app.close")
                    // Minimise and zoom have no meaning with one window, so they are decoration only.
                    Circle().fill(isTerminalOpen ? Color.white.opacity(0.25) : Color.gray.opacity(0.35)).frame(width: 13, height: 13).accessibilityHidden(true)
                    Circle().fill(isTerminalOpen ? Color.white.opacity(0.25) : Color.gray.opacity(0.35)).frame(width: 13, height: 13).accessibilityHidden(true)
                    Spacer()
                }
                .padding(.leading, 6)
            }
            .frame(height: 38)
            .foregroundStyle(isTerminalOpen ? Color.white : FiliusTheme.ink)
            .background(isTerminalOpen ? Color(hex: 0x0E1424) : Color(uiColor: .secondarySystemBackground))

            if isTerminalOpen {
                commandPromptShell
                modernCommandChips
            } else if runtimeWorkspaceDestination == .softwareManager {
                modernSoftwareStore
            } else {
                ScrollView {
                    modernWindowContent
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .accessibilityIdentifier("runtime.workspace.contentScroll")
                .background(Color(uiColor: .systemBackground))
            }
        }
        .frame(maxWidth: 980, maxHeight: .infinity)
        .background(isTerminalOpen ? Color(hex: 0x0E1424) : Color(uiColor: .systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.12)))
        .shadow(color: .black.opacity(0.4), radius: 25, y: 20)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.workspace.window")
    }

    @ViewBuilder private var modernWindowContent: some View {
        switch runtimeWorkspaceDestination {
        case .desktop, .runtimeProgram(.commandPrompt): EmptyView()
        case .softwareManager: installerSection
        case let .runtimeProgram(program): appShellSection(for: program)
        case let .protocolApplication(definition): protocolApplicationShell(definition: definition)
        }
    }

    /// Chips fill or run a command; they never touch the model themselves.
    private var modernCommandChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(["ping", "ipconfig", "traceroute", "nslookup", "help"], id: \.self) { word in
                    Button(word) { runChip(word) }
                        .font(.caption.monospaced())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("runtime.terminal.chip.\(word)")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .background(Color.black)
    }

    /// Commands that need a target get typed with a space; the rest run at once.
    func runChip(_ word: String) {
        if ["ipconfig", "help"].contains(word) {
            command = word
            executeTerminalCommand()
        } else {
            command = "\(word) "
        }
    }

    // Dock: installed apps, then Software, then Data exchange.
    private var modernDock: some View {
        // Hugs its apps when they fit, scrolls when a device has many installed.
        ViewThatFits(in: .horizontal) {
            modernDockItems
            ScrollView(.horizontal, showsIndicators: false) { modernDockItems }
        }
        .fixedSize(horizontal: false, vertical: true)
        .modernDesktopGlass(cornerRadius: 22)
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityIdentifier("runtime.workspace.taskbar")
    }

    private var modernDockItems: some View {
            HStack(alignment: .top, spacing: 4) {
                ForEach(TopologyRuntimeInstallableProgram.allCases.filter { installedPrograms.contains($0) }, id: \.self) { program in
                    Button { onLaunchProgram(program) } label: {
                        modernDockItem(program.desktopName, symbol: program.fallbackSystemImage,
                                       color: program.dockColor,
                                       running: runtimeWorkspaceDestination == .runtimeProgram(program))
                    }
                    .buttonStyle(RuntimeDesktopIconButtonStyle())
                    .accessibilityIdentifier("runtime.device.launch.\(program.rawValue)")
                }
                ForEach(installedProtocolDefinitions) { definition in
                    Button { onLaunchProtocolApplication(definition.id) } label: {
                        modernDockItem(definition.name, symbol: definition.role == .client ? "arrow.left.arrow.right" : "server.rack",
                                       color: Color(hex: 0x6366F1),
                                       running: runtimeWorkspaceDestination == .protocolApplication(definition))
                    }
                    .buttonStyle(RuntimeDesktopIconButtonStyle())
                    .accessibilityIdentifier("runtime.device.launch.protocol.\(definition.id.uuidString)")
                }
                Button(action: openSoftwareStore) {
                    modernDockItem(FiliusLocalization.t("desktop.dock.software"), symbol: "bag",
                                   color: FiliusTheme.brandRed, running: runtimeWorkspaceDestination == .softwareManager)
                }
                .buttonStyle(RuntimeDesktopIconButtonStyle())
                .accessibilityIdentifier("runtime.device.install.open")
                Rectangle().fill(Color.white.opacity(0.35)).frame(width: 1, height: 52)
                NavigationLink { packetExchangeDestination } label: {
                    modernDockItem(FiliusLocalization.t("ui.69c4593fb91f"), symbol: "waveform.path.ecg",
                                   color: Color.white.opacity(0.22), running: false)
                }
                .buttonStyle(RuntimeDesktopIconButtonStyle())
                .accessibilityIdentifier("runtime.desktop.dock.dataExchange")
            }
            .padding(.horizontal, 10)
            .padding(.top, 10)
            .padding(.bottom, 6)
    }

    private func modernDockItem(_ title: String, symbol: String, color: Color, running: Bool) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.title3.weight(.medium))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .shadow(color: .black.opacity(0.25), radius: 5, y: 4)
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.white)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Circle().fill(Color.white.opacity(running ? 0.9 : 0)).frame(width: 4, height: 4)
        }
        .frame(width: 76)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(running ? .isSelected : [])
    }
}

extension TopologyRuntimeInstallableProgram {
    var dockColor: Color {
        switch self {
        case .commandPrompt: return FiliusTheme.inkOnLight
        case .webBrowser: return Color(hex: 0x2563EB)
        case .fileExplorer: return Color(hex: 0x0EA5E9)
        case .textEditor: return Color(hex: 0xF59E0B)
        case .imageViewer: return Color(hex: 0xEC4899)
        case .emailClient, .emailServer: return Color(hex: 0xE8710A)
        case .firewall: return Color(hex: 0xDC2626)
        default: return Color(hex: 0x16A34A)
        }
    }
}

private extension View {
    func modernDesktopGlass(cornerRadius: CGFloat) -> some View {
        background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).stroke(Color.white.opacity(0.25)))
    }
}
