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
