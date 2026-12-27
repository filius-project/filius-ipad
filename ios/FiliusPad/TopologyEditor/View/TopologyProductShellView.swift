import SwiftUI

struct TopologyContextualHelpSheet: View {
    let context: TopologyProductHelpContext

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(context.title, systemImage: contextIcon)
                            .font(.headline)
                        Text(context.summary)
                            .font(.body)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("productShell.help.context")

                    NavigationLink {
                        FiliusHandbookView(startPage: .forContext(context), embedded: true)
                    } label: {
                        Label(FiliusLocalization.t("handbook.open"), systemImage: "book.closed")
                    }
                    .accessibilityIdentifier("productShell.help.handbook")
                } header: {
                    Text(FiliusLocalization.t("ui.98bd5cd47690"))
                }

                Section(FiliusLocalization.t("ui.7afff4b5103b")) {
                    ForEach(context.steps) { step in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(step.title)
                                .font(.headline)
                            Text(step.detail)
                                .font(.body)
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("productShell.help.step.\(step.id)")
                    }
                }

                Section(FiliusLocalization.t("ui.42525a112f15")) {
                    Text(FiliusLocalization.t("ui.9edb008d2cd0"))
                }
            }
            .navigationTitle(FiliusLocalization.t("ui.b74af50bb9c6"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(FiliusLocalization.t("ui.44424b18700e")) { dismiss() }
                        .accessibilityIdentifier("productShell.help.close")
                }
            }
        }
        .accessibilityIdentifier("productShell.help.sheet")
    }

    private var contextIcon: String {
        switch context {
        case .design:
            return "hammer"
        case .documentation:
            return "text.badge.plus"
        case .simulation:
            return "play.circle"
        }
    }
}

struct TopologyProductInformationSheet: View {
    let metadata: TopologyProductMetadata

    @Environment(\.dismiss) private var dismiss
    @State private var selectedLegalDocument: TopologyLegalDocument?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(metadata.appName)
                            .font(.title2.bold())
                        Text(FiliusLocalization.t("product.version", metadata.version, metadata.build))
                            .font(.headline)
                        Text(metadata.bundleIdentifier)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("productShell.info.version")
                }

                Section(FiliusLocalization.t("ui.b744461a8078")) {
                    Text(FiliusLocalization.t("product.purpose"))
                    Text(FiliusLocalization.t("ui.b6de44cd448b"))
                }

                Section(FiliusLocalization.t("ui.a0dcbd4b0c9d")) {
                    LabeledContent(FiliusLocalization.t("ui.312386841084"), value: metadata.repositoryName)
                    LabeledContent(FiliusLocalization.t("ui.a0dcbd4b0c9d"), value: FiliusLocalization.t("product.license"))
                    LabeledContent(
                        FiliusLocalization.t("product.additionalPermission"),
                        value: FiliusLocalization.t("product.additionalPermissionEffectiveDate")
                    )
                    LabeledContent(
                        FiliusLocalization.t("product.repositoryEvidence"),
                        value: TopologyProductMetadata.repositoryLicenseEvidenceFiles.joined(separator: ", ")
                    )
                    Text(FiliusLocalization.t("product.attribution"))
                        .font(.footnote.weight(.semibold))
                    Text(FiliusLocalization.t("product.independentStatus"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text(FiliusLocalization.t("product.licenseNote"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .accessibilityIdentifier("productShell.info.license")

                Section(FiliusLocalization.t("product.legalTexts")) {
                    ForEach(TopologyLegalDocument.allCases) { document in
                        Button(document.title) {
                            selectedLegalDocument = document
                        }
                        .accessibilityIdentifier("productShell.info.legal.\(document.rawValue)")
                    }
                }
                .accessibilityIdentifier("productShell.info.legalTexts")
            }
            .navigationTitle(FiliusLocalization.t("ui.0eb5ed506e49"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(FiliusLocalization.t("ui.44424b18700e")) { dismiss() }
                        .accessibilityIdentifier("productShell.info.close")
                }
            }
        }
        .sheet(item: $selectedLegalDocument) { document in
            TopologyLegalDocumentSheet(document: document)
        }
        .accessibilityIdentifier("productShell.info.sheet")
    }
}

enum TopologyLegalDocument: String, CaseIterable, Identifiable {
    case gplV2
    case gplV3
    case applePlatformPermissionHash

    var id: String { rawValue }

    var filename: String {
        switch self {
        case .gplV2:
            return "GPLv2.txt"
        case .gplV3:
            return "GPLv3.txt"
        case .applePlatformPermissionHash:
            return "Apple-Platform-Additional-Permission.sha256"
        }
    }

    var title: String {
        switch self {
        case .gplV2:
            return FiliusLocalization.t("product.legal.gplV2")
        case .gplV3:
            return FiliusLocalization.t("product.legal.gplV3")
        case .applePlatformPermissionHash:
            return FiliusLocalization.t("product.legal.applePermissionHash")
        }
    }

    var content: String {
        let url = Bundle.main.url(forResource: filename, withExtension: nil)
            ?? Bundle.main.url(forResource: filename, withExtension: nil, subdirectory: "Legal")
        guard let url,
              let contents = try? String(contentsOf: url, encoding: .utf8) else {
            return FiliusLocalization.t("product.legal.unavailable", filename)
        }
        return contents
    }
}

struct TopologyLegalDocumentSheet: View {
    let document: TopologyLegalDocument

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(document.content)
                    .font(.system(.footnote, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            .navigationTitle(document.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(FiliusLocalization.t("ui.44424b18700e")) { dismiss() }
                        .accessibilityIdentifier("productShell.info.legal.close")
                }
            }
        }
        .accessibilityIdentifier("productShell.info.legal.sheet.\(document.rawValue)")
    }
}

struct TopologyProductSettingsSheet: View {
    @Binding var preferences: TopologyAppPreferences
    var canShowGuidedTour = true
    let onShowGuidedTour: () -> Void
    let onRestoreDefaults: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section(FiliusLocalization.t("ui.8e34943c353e")) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(FiliusLocalization.t("ui.6899d664860e"))
                            Spacer()
                            Text(preferences.simulationSpeed.displayValue)
                                .monospacedDigit()
                                .accessibilityIdentifier("productShell.settings.speed.value")
                        }

                        Slider(
                            value: speedBinding,
                            in: Double(TopologySimulationSpeed.minimumPercent)...Double(TopologySimulationSpeed.maximumPercent),
                            step: 1
                        )
                        .accessibilityLabel(FiliusLocalization.t("ui.6899d664860e"))
                        .accessibilityValue(preferences.simulationSpeed.accessibilityValue)
                        .accessibilityHint(FiliusLocalization.t("ui.aa414b72d26c"))
                        .accessibilityIdentifier("productShell.settings.speed.slider")
                    }

                    Toggle(FiliusLocalization.t("ui.2f07162e3a45"), isOn: $preferences.showsVirtualClock)
                        .accessibilityIdentifier("productShell.settings.virtualClock.toggle")
                }

                Section(FiliusLocalization.t("settings.language.title")) {
                    Picker(
                        FiliusLocalization.t("settings.language.title"),
                        selection: $preferences.language
                    ) {
                        ForEach(FiliusAppLanguage.allCases) { language in
                            Text(language.localizedTitle)
                                .tag(language)
                        }
                    }
                    .pickerStyle(.menu)
                    .accessibilityLabel(FiliusLocalization.t("settings.language.title"))
                    .accessibilityValue(preferences.language.localizedTitle)
                    .accessibilityIdentifier("productShell.settings.language.picker")
                }

                Section(FiliusLocalization.t("settings.appearance.title")) {
                    Picker(
                        FiliusLocalization.t("settings.appearance.mode"),
                        selection: $preferences.appearance
                    ) {
                        ForEach(FiliusAppearance.allCases) { mode in
                            Text(mode.localizedTitle).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .disabled(preferences.classicLayoutEnabled)
                    .accessibilityLabel(FiliusLocalization.t("settings.appearance.mode"))
                    .accessibilityValue(preferences.appearance.localizedTitle)
                    .accessibilityIdentifier("productShell.settings.appearance.mode.picker")

                    if preferences.classicLayoutEnabled {
                        Text(FiliusLocalization.t("settings.appearance.mode.classicNote"))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    Toggle(
                        FiliusLocalization.t("settings.appearance.classicLayout"),
                        isOn: $preferences.classicLayoutEnabled
                    )
                    .accessibilityIdentifier("productShell.settings.appearance.classicLayout.toggle")

                    Text(FiliusLocalization.t("settings.appearance.classicLayout.detail"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section(FiliusLocalization.t("settings.simulationDetails.title")) {
                    Toggle(
                        FiliusLocalization.t("settings.simulationDetails.detailedProtocolBehavior"),
                        isOn: $preferences.detailedProtocolBehaviorEnabled
                    )
                    .accessibilityIdentifier("productShell.settings.simulationDetails.detailedProtocolBehavior.toggle")

                    Text(FiliusLocalization.t("settings.simulationDetails.detailedProtocolBehavior.detail"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section(FiliusLocalization.t("settings.experimental.title")) {
                    Toggle(
                        FiliusLocalization.t("settings.experimental.protocolApplications"),
                        isOn: $preferences.experimentalProtocolApplicationsEnabled
                    )
                    .accessibilityIdentifier("productShell.settings.experimental.protocolApplications.toggle")

                    Text(FiliusLocalization.t("settings.experimental.protocolApplications.detail"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section(FiliusLocalization.t("tour.settings.section")) {
                    Button {
                        onShowGuidedTour()
                    } label: {
                        Label(FiliusLocalization.t("tour.settings.rerun"), systemImage: "questionmark.circle")
                    }
                    .disabled(!canShowGuidedTour)
                    .accessibilityIdentifier("productShell.settings.guidedTour")

                    if !canShowGuidedTour {
                        Text(FiliusLocalization.t("tour.settings.unavailable"))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section(FiliusLocalization.t("ui.5818989406eb")) {
                    Text(FiliusLocalization.t("ui.1f420ec6431a"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section {
                    Button(FiliusLocalization.t("ui.a249dcc85b13"), role: .destructive) {
                        onRestoreDefaults()
                    }
                    .accessibilityIdentifier("productShell.settings.reset")
                }
            }
            .navigationTitle(FiliusLocalization.t("ui.3e5af3d1b00c"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(FiliusLocalization.t("ui.708ad54eca23")) { dismiss() }
                        .accessibilityIdentifier("productShell.settings.close")
                }
            }
        }
        .accessibilityIdentifier("productShell.settings.sheet")
    }

    private var speedBinding: Binding<Double> {
        Binding(
            get: { Double(preferences.simulationSpeed.percent) },
            set: { preferences.setSimulationSpeed(percent: Int($0.rounded())) }
        )
    }
}

struct TopologyVirtualClockStatusView: View {
    let currentTimeMilliseconds: UInt64
    let speed: TopologySimulationSpeed

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(FiliusLocalization.t("ui.ec905c91e461"))
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(FiliusLocalization.t("settings.clock.display", currentTimeMilliseconds, speed.displayValue))
                .font(.caption.monospacedDigit().weight(.medium))
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(FiliusLocalization.t("ui.ec905c91e461"))
        .accessibilityValue(FiliusLocalization.t("settings.speed.status", String(currentTimeMilliseconds), String(speed.percent)))
        .accessibilityIdentifier("simulation.virtualClock.status")
    }
}


/// Pick between the redesign and the Filius 1.0 layout. Used in the tour and in What's new.
struct FiliusLayoutChoice: View {
    @Binding var classicLayoutEnabled: Bool

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                option(classic: false, icon: "rectangle.3.group", key: "modern")
                option(classic: true, icon: "menubar.rectangle", key: "classic")
            }
            Text(FiliusLocalization.t("layout.choice.hint"))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: 560)
    }

    private func option(classic: Bool, icon: String, key: String) -> some View {
        let isSelected = classicLayoutEnabled == classic
        return Button {
            classicLayoutEnabled = classic
        } label: {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 34, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                Text(FiliusLocalization.t("layout.choice.\(key).title"))
                    .font(.headline)
                Text(FiliusLocalization.t("layout.choice.\(key).detail"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 170)
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor : Color.secondary.opacity(0.3), lineWidth: isSelected ? 2 : 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("layout.choice.\(key)")
    }
}

/// What changed in this release, shown once on the first start after an update.
enum FiliusWhatsNew {
    /// Bump with each release that has a note, and replace the `whatsNew.item.*` strings.
    static let release = "2.0"
    static let items: [(icon: String, key: String)] = [
        ("sparkles", "design"),
        ("square.3.layers.3d", "lens"),
        ("slider.horizontal.3", "inspector")
    ]
}

struct FiliusWhatsNewView: View {
    @Binding var classicLayoutEnabled: Bool
    let onDone: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    ForEach(FiliusWhatsNew.items, id: \.key) { item in
                        HStack(alignment: .top, spacing: 16) {
                            Image(systemName: item.icon)
                                .font(.title2)
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 36)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(FiliusLocalization.t("whatsNew.item.\(item.key).title")).font(.headline)
                                Text(FiliusLocalization.t("whatsNew.item.\(item.key).detail"))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    Divider()
                    Text(FiliusLocalization.t("whatsNew.layout.title")).font(.headline)
                    FiliusLayoutChoice(classicLayoutEnabled: $classicLayoutEnabled)
                        .frame(maxWidth: .infinity)
                }
                .padding(28)
            }
            .safeAreaInset(edge: .bottom) {
                Button(action: onDone) {
                    Text(FiliusLocalization.t("whatsNew.done")).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(20)
                .background(.bar)
                .accessibilityIdentifier("whatsNew.done")
            }
            .navigationTitle(FiliusLocalization.t("whatsNew.title"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .accessibilityIdentifier("whatsNew.sheet")
    }
}

struct TopologyGuidedTourView: View {
    @Binding var classicLayoutEnabled: Bool
    let onSkip: () -> Void
    let onComplete: () -> Void

    @State private var selection = 0

    /// Pages for the chosen layout: the new design gets its own texts and the lens page.
    private var pages: [(icon: String, titleKey: String, detailKey: String)] {
        guard !classicLayoutEnabled else { return allPages.filter { $0.titleKey != "tour.lens.title" } }
        return allPages.map { page in
            Self.modernDetailKeys.contains(page.detailKey) ? (page.icon, page.titleKey, page.detailKey + ".modern") : page
        }
    }

    private static let modernDetailKeys: Set<String> = [
        "tour.files.detail", "tour.design.detail", "tour.canvas.detail",
        "tour.simulation.detail", "tour.documentation.detail", "tour.shortcuts.detail"
    ]

    private let allPages: [(icon: String, titleKey: String, detailKey: String)] = [
        ("network", "tour.welcome.title", "tour.welcome.detail"),
        ("rectangle.3.group", "tour.layout.title", "tour.layout.detail"),
        ("folder", "tour.files.title", "tour.files.detail"),
        ("hammer", "tour.design.title", "tour.design.detail"),
        ("cursorarrow.motionlines", "tour.canvas.title", "tour.canvas.detail"),
        ("square.3.layers.3d", "tour.lens.title", "tour.lens.detail"),
        ("play.fill", "tour.simulation.title", "tour.simulation.detail"),
        ("desktopcomputer", "tour.runtime.title", "tour.runtime.detail"),
        ("network.badge.shield.half.filled", "tour.traffic.title", "tour.traffic.detail"),
        ("pencil.and.outline", "tour.documentation.title", "tour.documentation.detail"),
        ("keyboard", "tour.shortcuts.title", "tour.shortcuts.detail")
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                TabView(selection: $selection) {
                    ForEach(pages.indices, id: \.self) { index in
                        let isLayoutPage = pages[index].titleKey == "tour.layout.title"
                        VStack(spacing: 24) {
                            // The layout page shows its own icons in the choice cards.
                            if !isLayoutPage {
                                Image(systemName: pages[index].icon)
                                    .font(.system(size: 72, weight: .medium))
                                    .symbolRenderingMode(.hierarchical)
                                    .foregroundStyle(Color.accentColor)
                                    .frame(height: 100)
                            }
                            Text(FiliusLocalization.t(pages[index].titleKey))
                                .font(.largeTitle.bold())
                                .multilineTextAlignment(.center)
                            Text(FiliusLocalization.t(pages[index].detailKey))
                                .font(.body)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 560)
                                .fixedSize(horizontal: false, vertical: true)
                            if isLayoutPage {
                                FiliusLayoutChoice(classicLayoutEnabled: $classicLayoutEnabled)
                            }
                        }
                        .padding(32)
                        .tag(index)
                        .accessibilityIdentifier("guidedTour.page.\(index)")
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))

                HStack {
                    Button(FiliusLocalization.t("tour.skip"), action: onSkip)
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("guidedTour.skip")
                    Spacer()
                    if selection > 0 {
                        Button(FiliusLocalization.t("tour.previous")) { selection -= 1 }
                            .buttonStyle(.bordered)
                    }
                    Button(selection == pages.count - 1 ? FiliusLocalization.t("tour.done") : FiliusLocalization.t("tour.next")) {
                        if selection == pages.count - 1 { onComplete() } else { selection += 1 }
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier(selection == pages.count - 1 ? "guidedTour.done" : "guidedTour.next")
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
            }
            .navigationTitle(FiliusLocalization.t("tour.title"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .accessibilityIdentifier("guidedTour.sheet")
    }
}
