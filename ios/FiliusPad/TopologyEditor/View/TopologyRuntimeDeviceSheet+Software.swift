import SwiftUI
import UIKit
import WebKit

extension TopologyRuntimeDeviceSheet {
    var installerSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            softwareManagerSectionTitle(FiliusLocalization.t("softwareManager.installed"))
            if installedPrograms.isEmpty {
                Text(FiliusLocalization.t("softwareManager.noneInstalled"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(TopologyRuntimeInstallableProgram.allCases.filter { installedPrograms.contains($0) }, id: \.self) { program in
                    softwareManagerRow(program: program, isInstalled: true)
                }
            }

            Divider()
            softwareManagerSectionTitle(FiliusLocalization.t("softwareManager.available"))
            ForEach(TopologyRuntimeInstallableProgram.allCases.filter { !installedPrograms.contains($0) }, id: \.self) { program in
                softwareManagerRow(program: program, isInstalled: false)
            }
            if protocolApplicationsEnabled {
                ForEach(protocolApplicationDefinitions.filter { !installedProtocolApplicationIDs.contains($0.id) }) { definition in
                    HStack(spacing: 10) {
                        RuntimeDesktopProtocolApplicationIcon(definition: definition, compact: true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(definition.name).font(.subheadline.weight(.semibold))
                            Text(FiliusLocalization.t(
                                "protocol.installer.description",
                                localizedProtocolRole(definition.role),
                                definition.transport.displayName,
                                Int(definition.port)
                            ))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Button(FiliusLocalization.t("ui.fd6c3ebf7bef")) {
                            onInstallProtocolApplication(definition.id)
                            installerExpanded = false
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("runtime.device.install.protocol.\(definition.id.uuidString)")
                    }
                }
            }

            Text(FiliusLocalization.t("softwareManager.dataPreserved"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.device.installer")
    }

    func softwareManagerSectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
    }

    func softwareManagerRow(program: TopologyRuntimeInstallableProgram, isInstalled: Bool) -> some View {
        HStack(spacing: 10) {
            RuntimeDesktopProgramIcon(program: program, compact: true)
            VStack(alignment: .leading, spacing: 2) {
                Text(program.desktopName).font(.subheadline.weight(.semibold))
                Text(program.desktopDescription).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if isInstalled {
                Button(FiliusLocalization.t("softwareManager.uninstall"), role: .destructive) {
                    onUninstallProgram(program)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("runtime.device.uninstall.\(program.rawValue)")
            } else {
                Button(FiliusLocalization.t("ui.fd6c3ebf7bef")) {
                    onInstallProgram(program)
                    installerExpanded = false
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("runtime.device.install.\(program.rawValue)")
            }
        }
    }
}

// MARK: - Redesign Phase 5: App Store-style Software app (Figma R4)

extension TopologyRuntimeInstallableProgram {
    /// Short, student-friendly text for the Software app; classic keeps desktopDescription.
    var storeDescription: String { FiliusLocalization.t("store.app.\(rawValue)") }
}

enum FiliusStoreCategory: String, CaseIterable {
    case discover, clients, servers, tools, installed

    var symbol: String {
        switch self {
        case .discover: return "star"
        case .clients: return "globe"
        case .servers: return "server.rack"
        case .tools: return "wrench.and.screwdriver"
        case .installed: return "checkmark"
        }
    }

    static func of(_ program: TopologyRuntimeInstallableProgram) -> FiliusStoreCategory {
        switch program {
        case .webBrowser, .simpleClient, .emailClient, .gnutella: return .clients
        case .webServer, .echoServer, .dnsServer, .dhcpServer, .emailServer: return .servers
        default: return .tools
        }
    }
}

/// GET installs and stays in the store, OPEN launches. Uninstall sits in the
/// Installed list and the context menu. Same actions as the classic installer.
extension TopologyRuntimeDeviceSheet {
    var modernSoftwareStore: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width >= 640
            HStack(spacing: 0) {
                if wide { storeSidebar.frame(width: 196) }
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if !wide { storeCategoryChips }
                        storeContent
                    }
                    .padding(22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .background(Color(uiColor: .systemBackground))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.device.installer")
    }

    private var storeSidebar: some View {
        VStack(alignment: .leading, spacing: 12) {
            storeSearchField
            VStack(alignment: .leading, spacing: 2) {
                ForEach(FiliusStoreCategory.allCases, id: \.self) { category in
                    Button {
                        storeCategory = category
                        storeSearch = ""
                    } label: {
                        Label(FiliusLocalization.t("store.category.\(category.rawValue)"), systemImage: category.symbol)
                            .font(.subheadline.weight(storeCategory == category ? .semibold : .medium))
                            .foregroundStyle(FiliusTheme.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(storeCategory == category ? Color.primary.opacity(0.08) : .clear,
                                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(storeCategory == category ? .isSelected : [])
                    .accessibilityIdentifier("store.category.\(category.rawValue)")
                }
            }
            Spacer()
            Text(storeInstalledSummary)
                .font(.caption2)
                .foregroundStyle(FiliusTheme.secondaryText)
        }
        .padding(12)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color(uiColor: .secondarySystemBackground))
    }

    private var storeCategoryChips: some View {
        VStack(alignment: .leading, spacing: 10) {
            storeSearchField
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(FiliusStoreCategory.allCases, id: \.self) { category in
                        Button {
                            storeCategory = category
                            storeSearch = ""
                        } label: {
                            Label(FiliusLocalization.t("store.category.\(category.rawValue)"), systemImage: category.symbol)
                                .font(.footnote.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .foregroundStyle(storeCategory == category ? FiliusTheme.canvasBackground : FiliusTheme.ink)
                                .background(storeCategory == category ? FiliusTheme.ink : Color.primary.opacity(0.06), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("store.category.\(category.rawValue)")
                    }
                }
            }
            Text(storeInstalledSummary).font(.caption2).foregroundStyle(FiliusTheme.secondaryText)
        }
    }

    private var storeSearchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(FiliusTheme.secondaryText)
            TextField(FiliusLocalization.t("store.search"), text: $storeSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("store.search")
        }
        .font(.subheadline)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var storeInstalledSummary: String {
        FiliusLocalization.t("store.installedSummary", deviceTitle,
                             installedPrograms.count, TopologyRuntimeInstallableProgram.allCases.count)
    }

    @ViewBuilder private var storeContent: some View {
        let query = storeSearch.trimmingCharacters(in: .whitespaces).lowercased()
        if !query.isEmpty {
            let hits = TopologyRuntimeInstallableProgram.allCases.filter {
                $0.desktopName.lowercased().contains(query) || $0.storeDescription.lowercased().contains(query)
            }
            storeTitle(FiliusLocalization.t("store.results"))
            if hits.isEmpty {
                Text(FiliusLocalization.t("store.noResults")).foregroundStyle(FiliusTheme.secondaryText)
            }
            storeGrid(hits)
        } else {
            storeTitle(FiliusLocalization.t("store.category.\(storeCategory.rawValue)"))
            switch storeCategory {
            case .discover:
                storeHero
                ForEach([FiliusStoreCategory.servers, .clients, .tools], id: \.self) { category in
                    storeSectionHeader(category)
                    storeGrid(Array(storePrograms(in: category).prefix(4)))
                }
                storeProtocolApps
            case .installed:
                storeGrid(TopologyRuntimeInstallableProgram.allCases.filter { installedPrograms.contains($0) })
                Text(FiliusLocalization.t("softwareManager.dataPreserved"))
                    .font(.caption)
                    .foregroundStyle(FiliusTheme.secondaryText)
            default:
                storeGrid(storePrograms(in: storeCategory))
            }
        }
    }

    private func storePrograms(in category: FiliusStoreCategory) -> [TopologyRuntimeInstallableProgram] {
        TopologyRuntimeInstallableProgram.allCases.filter { FiliusStoreCategory.of($0) == category }
    }

    private func storeTitle(_ text: String) -> some View {
        Text(text).font(.title.weight(.bold)).foregroundStyle(FiliusTheme.ink)
    }

    private func storeSectionHeader(_ category: FiliusStoreCategory) -> some View {
        HStack {
            Text(FiliusLocalization.t("store.category.\(category.rawValue)"))
                .font(.headline)
                .foregroundStyle(FiliusTheme.ink)
            Spacer()
            Button(FiliusLocalization.t("store.seeAll")) { storeCategory = category }
                .font(.footnote.weight(.medium))
                .foregroundStyle(FiliusTheme.link)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .accessibilityIdentifier("store.seeAll.\(category.rawValue)")
        }
        .padding(.top, 4)
    }

    /// The featured app is the web server, the classic first lesson.
    private var storeHero: some View {
        let program = TopologyRuntimeInstallableProgram.webServer
        return HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(FiliusLocalization.t("store.featured").uppercased())
                    .font(.caption2.weight(.bold))
                    .tracking(0.6)
                    .foregroundStyle(Color(hex: 0x8FCF5C))
                Text(FiliusLocalization.t("store.hero.title"))
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                Text(FiliusLocalization.t("store.hero.body"))
                    .font(.footnote)
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                storeActionButton(program, onDark: true)
                    .padding(.top, 2)
            }
            Spacer(minLength: 8)
            Image(systemName: "server.rack")
                .font(.system(size: 40, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 96, height: 96)
                .background(FiliusTheme.simulateGreen, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .accessibilityHidden(true)
        }
        .padding(22)
        .background(
            LinearGradient(colors: [Color(hex: 0x172140), Color(hex: 0x177A52)], startPoint: .leading, endPoint: .trailing),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("store.hero")
    }

    private func storeGrid(_ programs: [TopologyRuntimeInstallableProgram]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 16)], alignment: .leading, spacing: 6) {
            ForEach(programs, id: \.self) { program in
                storeRow(program)
            }
        }
    }

    private func storeRow(_ program: TopologyRuntimeInstallableProgram) -> some View {
        let installed = installedPrograms.contains(program)
        return HStack(spacing: 12) {
            Image(systemName: program.fallbackSystemImage)
                .font(.title3.weight(.medium))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(program.dockColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(program.desktopName).font(.subheadline.weight(.semibold)).foregroundStyle(FiliusTheme.ink)
                Text(program.storeDescription)
                    .font(.caption)
                    .foregroundStyle(FiliusTheme.secondaryText)
                    .lineLimit(2)
                if installed && storeCategory == .installed {
                    Button(FiliusLocalization.t("softwareManager.uninstall"), role: .destructive) {
                        onUninstallProgram(program)
                    }
                    .font(.caption.weight(.semibold))
                    .accessibilityIdentifier("runtime.device.uninstall.\(program.rawValue)")
                }
            }
            Spacer(minLength: 6)
            storeActionButton(program, onDark: false)
        }
        .padding(.vertical, 8)
        .contextMenu {
            if installed {
                Button(FiliusLocalization.t("softwareManager.uninstall"), systemImage: "trash", role: .destructive) {
                    onUninstallProgram(program)
                }
            }
        }
    }

    private func storeActionButton(_ program: TopologyRuntimeInstallableProgram, onDark: Bool) -> some View {
        let installed = installedPrograms.contains(program)
        return Button {
            if installed {
                installerExpanded = false
                onLaunchProgram(program)
            } else {
                onInstallProgram(program)
            }
        } label: {
            Text(FiliusLocalization.t(installed ? "store.open" : "store.get"))
                .font(.caption.weight(.bold))
                .padding(.horizontal, 14)
                .padding(.vertical, 5)
                .foregroundStyle(installed || onDark ? Color.white : Color(hex: 0x2563EB))
                .background(installed ? Color(hex: 0x2563EB) : (onDark ? Color.white.opacity(0.2) : Color.primary.opacity(0.08)),
                            in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(FiliusLocalization.t(installed ? "store.open.label" : "store.get.label", program.desktopName))
        .accessibilityIdentifier(onDark ? "store.hero.action"
            : installed ? "runtime.device.launch.store.\(program.rawValue)" : "runtime.device.install.\(program.rawValue)")
    }

    @ViewBuilder private var storeProtocolApps: some View {
        let available = protocolApplicationsEnabled
            ? protocolApplicationDefinitions.filter { !installedProtocolApplicationIDs.contains($0.id) } : []
        if !available.isEmpty {
            Text(FiliusLocalization.t("store.protocolApps")).font(.headline).foregroundStyle(FiliusTheme.ink).padding(.top, 4)
            ForEach(available) { definition in
                HStack(spacing: 12) {
                    RuntimeDesktopProtocolApplicationIcon(definition: definition, compact: true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(definition.name).font(.subheadline.weight(.semibold))
                        Text(FiliusLocalization.t("protocol.installer.description",
                                                  localizedProtocolRole(definition.role),
                                                  definition.transport.displayName, Int(definition.port)))
                            .font(.caption)
                            .foregroundStyle(FiliusTheme.secondaryText)
                    }
                    Spacer()
                    Button(FiliusLocalization.t("store.get")) { onInstallProtocolApplication(definition.id) }
                        .font(.caption.weight(.bold))
                        .buttonStyle(.bordered)
                        .clipShape(Capsule())
                        .accessibilityIdentifier("runtime.device.install.protocol.\(definition.id.uuidString)")
                }
            }
        }
    }
}
