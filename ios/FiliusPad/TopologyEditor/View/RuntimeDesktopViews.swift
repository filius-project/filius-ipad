import SwiftUI
import UIKit
import WebKit

struct RuntimeDesktopBackgroundView: View {
    var body: some View {
        GeometryReader { proxy in
            if let image = TopologyParityAssetLoader.load(relativePath: "desktop/hintergrundbild.png") {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.20, green: 0.45, blue: 0.80),
                        Color(red: 0.12, green: 0.30, blue: 0.62)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
    }
}

struct RuntimeDesktopInstallerIcon: View {
    let isExpanded: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 4) {
                RuntimeDesktopImageView(
                    relativePath: "desktop/icon_softwareinstallation.png",
                    fallbackSystemImage: "shippingbox"
                )
                .frame(width: 42, height: 42)

                HStack(spacing: 2) {
                    Text(FiliusLocalization.t("ui.b32f3008bf03"))

                    if isExpanded {
                        Image(systemName: "chevron.down")
                            .accessibilityHidden(true)
                    }
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white)
            }
            .padding(6)
            .background(Color.black.opacity(0.18))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("runtime.device.install.open")
    }
}

struct RuntimeInterfaceConfigurationRow: View {
    let item: TopologyRuntimeInterfaceConfigurationItem
    let identifierPrefix: String
    let onSave: (String, String) -> Void

    @State private var ipAddress: String
    @State private var subnetMask: String

    init(
        item: TopologyRuntimeInterfaceConfigurationItem,
        identifierPrefix: String,
        onSave: @escaping (String, String) -> Void
    ) {
        self.item = item
        self.identifierPrefix = identifierPrefix
        self.onSave = onSave
        _ipAddress = State(initialValue: item.configuration?.ipAddress ?? "")
        _subnetMask = State(initialValue: item.configuration?.subnetMask ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(item.label.uppercased())
                .font(.caption.weight(.bold))
                .accessibilityIdentifier("\(rowIdentifier).label")

            TextField(FiliusLocalization.t("runtime.field.ipv4Address"), text: $ipAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.numbersAndPunctuation)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("\(rowIdentifier).ip")

            TextField(FiliusLocalization.t("runtime.field.subnetMask"), text: $subnetMask)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.numbersAndPunctuation)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("\(rowIdentifier).subnet")

            Button(FiliusLocalization.t("runtime.save", item.label.uppercased())) {
                onSave(ipAddress, subnetMask)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("\(rowIdentifier).save")
        }
        .padding(10)
        .background(Color(uiColor: .tertiarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(rowIdentifier)
        .onChange(of: item.configuration) { _, newConfiguration in
            ipAddress = newConfiguration?.ipAddress ?? ""
            subnetMask = newConfiguration?.subnetMask ?? ""
        }
    }

    private var rowIdentifier: String {
        "\(identifierPrefix).interface.\(item.label.lowercased())"
    }
}

struct RuntimeDesktopIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .brightness(configuration.isPressed ? 0.08 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .contentShape(.rect)
    }
}

struct RuntimeDesktopProtocolApplicationIcon: View {
    let definition: TopologyProtocolApplicationDefinition
    var compact = false

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: definition.role == .client ? "arrow.left.arrow.right.circle.fill" : "server.rack")
                .font(.system(size: compact ? 24 : 34, weight: .semibold))
                .foregroundStyle(.white, Color.blue)
                .frame(width: compact ? 32 : 42, height: compact ? 32 : 42)
            Text(definition.name)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(compact ? Color.primary : Color.white)
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .frame(minWidth: compact ? 44 : 68)
    }
}

struct RuntimeDesktopProgramIcon: View {
    let program: TopologyRuntimeInstallableProgram
    var compact = false

    var body: some View {
        VStack(spacing: 4) {
            RuntimeDesktopImageView(
                relativePath: program.desktopIconRelativePath,
                fallbackSystemImage: program.fallbackSystemImage
            )
            .frame(width: compact ? 24 : 42, height: compact ? 24 : 42)

            if !compact {
                Text(program.desktopName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white)
            }
        }
        .padding(compact ? 0 : 6)
        .background(compact ? Color.clear : Color.black.opacity(0.18))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct RuntimeDesktopImageView: View {
    let relativePath: String
    let fallbackSystemImage: String

    var body: some View {
        if let image = TopologyParityAssetLoader.load(relativePath: relativePath) {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
        } else {
            Image(systemName: fallbackSystemImage)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .foregroundStyle(.white)
        }
    }
}
