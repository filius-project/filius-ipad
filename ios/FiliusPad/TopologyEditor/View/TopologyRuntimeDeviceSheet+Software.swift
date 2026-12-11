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
