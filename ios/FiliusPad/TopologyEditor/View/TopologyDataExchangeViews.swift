import SwiftUI
import UIKit
import WebKit

struct TopologyPresentedLayerPath: Identifiable {
    let id = UUID()
    let title: String
    let path: TopologyPacketLayerPath
}

struct TopologyPacketExchangeDestination: View {
    let tabs: [TopologyPacketCaptureTab]
    let rows: [TopologyPacketMessageRow]
    let packetLayerPath: (TopologyPacketCaptureIdentity, Bool) -> TopologyPacketLayerPath
    let onReset: () -> Void
    let onExport: (UUID?) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        TopologyLayeredExchangeWindow(
            tabs: tabs,
            rows: rows,
            packetLayerPath: packetLayerPath,
            onReset: onReset,
            onExport: onExport,
            onClose: { dismiss() }
        )
        .padding(16)
        .background(FiliusExperienceTokens.runtimeWindowSurface)
        .navigationBarBackButtonHidden()
        .accessibilityIdentifier("runtime.packet-exchange.destination")
    }
}

enum TopologyDenseLayoutPolicy {
    static func usesCompactPresentation(width: CGFloat) -> Bool {
        width < 760
    }
}

struct TopologyLayeredExchangeWindow: View {
    let tabs: [TopologyPacketCaptureTab]
    let rows: [TopologyPacketMessageRow]
    let packetLayerPath: (TopologyPacketCaptureIdentity, Bool) -> TopologyPacketLayerPath
    let onReset: () -> Void
    let onExport: (UUID?) -> Void
    let onClose: () -> Void

    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @State private var selectedInterfaceID: UUID?
    @State private var selectedRowID: UInt64?
    @State private var showsNetworkAccess = true
    @State private var showsNetwork = true
    @State private var showsTransport = true
    @State private var showsApplication = true
    @State private var autoscroll = true
    @State private var presentedLayerPath: TopologyPresentedLayerPath?
    @State private var filterText = ""
    @State private var viewMode: FiliusExchangeViewMode = .timeline

    /// Redesign: the light bottom panel with Timeline and List views (Figma R2).
    let modernStyle: Bool
    let modernAccessory: AnyView?
    /// Header only, so the network stays visible on smaller iPads.
    var modernCollapsed = false
    let onSelectPacket: (TopologyPacketMessageRow?) -> Void

    init(
        tabs: [TopologyPacketCaptureTab],
        rows: [TopologyPacketMessageRow],
        packetLayerPath: @escaping (TopologyPacketCaptureIdentity, Bool) -> TopologyPacketLayerPath,
        onReset: @escaping () -> Void,
        onExport: @escaping (UUID?) -> Void,
        onClose: @escaping () -> Void,
        modernStyle: Bool = false,
        modernAccessory: AnyView? = nil,
        modernCollapsed: Bool = false,
        onSelectPacket: @escaping (TopologyPacketMessageRow?) -> Void = { _ in }
    ) {
        self.modernStyle = modernStyle
        self.modernAccessory = modernAccessory
        self.modernCollapsed = modernCollapsed
        self.onSelectPacket = onSelectPacket
        self.tabs = tabs
        self.rows = rows
        self.packetLayerPath = packetLayerPath
        self.onReset = onReset
        self.onExport = onExport
        self.onClose = onClose
        _selectedInterfaceID = State(initialValue: tabs.first?.interfaceID)
    }

    var body: some View {
        if modernStyle {
            modernBody
                .sheet(item: $presentedLayerPath) { presentation in
                    TopologyLayerPathView(title: presentation.title, path: presentation.path)
                        .presentationDetents([.large])
                        .presentationDragIndicator(.visible)
                }
                .onChange(of: tabs.map(\.interfaceID)) { _, interfaceIDs in
                    if selectedInterfaceID == nil || !interfaceIDs.contains(selectedInterfaceID!) {
                        selectedInterfaceID = interfaceIDs.first
                        selectedRowID = nil
                    }
                }
                .onChange(of: selectedRowID) { _, _ in onSelectPacket(selectedRow) }
        } else {
            classicBody
        }
    }

    private var classicBody: some View {
        GeometryReader { proxy in
            let compact = TopologyDenseLayoutPolicy.usesCompactPresentation(width: proxy.size.width)
            VStack(spacing: 0) {
                packetToolbar(compact: compact)

                if tabs.isEmpty {
                    ContentUnavailableView(
                        FiliusLocalization.t("packet.exchange.empty"),
                        systemImage: "network.slash",
                        description: Text(FiliusLocalization.t("ui.8b89cad34fa9"))
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(white: 0.2))
                } else {
                    tabStrip
                    if compact {
                        VStack(spacing: 0) {
                            compactMessageList
                            Divider()
                            messageDetails
                                .frame(maxHeight: 240)
                        }
                    } else {
                        HStack(spacing: 0) {
                            messageTable
                            Divider()
                            messageDetails
                                .frame(width: 290)
                        }
                    }
                }
            }
        }
        .background(Color(white: 0.2))
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(Color.black.opacity(0.55), lineWidth: 1)
        }
        .shadow(radius: 8, y: 3)
        .accessibilityIdentifier("runtime.packet-exchange.window")
        .sheet(item: $presentedLayerPath) { presentation in
            TopologyLayerPathView(title: presentation.title, path: presentation.path)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .onChange(of: tabs.map(\.interfaceID)) { _, interfaceIDs in
            if selectedInterfaceID == nil || !interfaceIDs.contains(selectedInterfaceID!) {
                selectedInterfaceID = interfaceIDs.first
                selectedRowID = nil
            }
        }
    }

    @ViewBuilder
    private func packetToolbar(compact: Bool) -> some View {
        if compact {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(FiliusLocalization.t("ui.69c4593fb91f"))
                        .font(.headline)
                    Spacer()
                    Button(action: onClose) { Image(systemName: "xmark") }
                        .buttonStyle(.bordered)
                        .accessibilityLabel(FiliusLocalization.t("ui.44424b18700e"))
                        .accessibilityIdentifier("runtime.packet-exchange.close")
                }
                HStack(spacing: 8) {
                    layerMenu
                    Toggle(FiliusLocalization.t("ui.76b972ba949f"), isOn: $autoscroll)
                        .font(.caption)
                        .accessibilityIdentifier("runtime.packet-exchange.autoscroll")
                    Spacer()
                    exportButton
                    resetButton
                }
                connectionFilterField
            }
            .padding(8)
            .background(Color(uiColor: .systemBackground))
            .overlay(alignment: .topLeading) {
                Color.clear
                    .frame(width: 1, height: 1)
                    .accessibilityElement()
                    .accessibilityIdentifier("runtime.packet-exchange.compact-toolbar")
            }
        } else {
            HStack(spacing: 8) {
                Text(FiliusLocalization.t("ui.69c4593fb91f"))
                    .font(.headline)
                Spacer()
                layerMenu
                Toggle(FiliusLocalization.t("ui.76b972ba949f"), isOn: $autoscroll)
                    .font(.caption)
                    .accessibilityIdentifier("runtime.packet-exchange.autoscroll")
                exportButton
                resetButton
                Button(action: onClose) { Image(systemName: "xmark") }
                    .buttonStyle(.bordered)
                    .accessibilityLabel(FiliusLocalization.t("ui.44424b18700e"))
                    .accessibilityIdentifier("runtime.packet-exchange.close")
            }
            .padding(.horizontal, 8)
            .frame(height: 38)
            .background(Color(uiColor: .systemBackground))
            connectionFilterField
                .padding(.horizontal, 8)
                .padding(.bottom, 6)
                .background(Color(uiColor: .systemBackground))
        }
    }

    private var connectionQuery: TopologyPacketConnectionQuery {
        TopologyPacketConnectionQuery.parse(filterText)
    }

    private var connectionSummaries: [UInt64: TopologyPacketConnectionSummary] {
        TopologyPacketConnectionFilter.summaries(for: rows)
    }

    /// Summary for the packet of one row only, so per-row actions stay cheap with large captures.
    private func rowConnectionSummaries(for row: TopologyPacketMessageRow) -> [UInt64: TopologyPacketConnectionSummary] {
        guard let packetIdentity = row.trace.packetIdentity else { return [:] }
        return TopologyPacketConnectionFilter.summaries(
            for: rows.filter { $0.trace.packetIdentity == packetIdentity }
        )
    }

    private var connectionFilterField: some View {
        let query = connectionQuery
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                if query.isActive {
                    Image(systemName: "line.3.horizontal.decrease.circle.fill")
                        .foregroundStyle(Color.orange)
                        .accessibilityLabel(FiliusLocalization.t("packet.filter.active"))
                        .accessibilityIdentifier("runtime.packet-exchange.filter.active")
                }
                TextField(
                    FiliusLocalization.t("packet.filter.placeholder"),
                    text: $filterText
                )
                .textFieldStyle(.roundedBorder)
                .font(.caption.monospaced())
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityLabel(FiliusLocalization.t("packet.filter.label"))
                .accessibilityIdentifier("runtime.packet-exchange.filter.field")
                if !filterText.isEmpty {
                    Button {
                        filterText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(FiliusLocalization.t("packet.filter.clear"))
                    .accessibilityIdentifier("runtime.packet-exchange.filter.clear")
                }
                if query.isActive {
                    Text(FiliusLocalization.t("packet.filter.count", selectedRows.count, layerFilteredRows.count))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("runtime.packet-exchange.filter.count")
                }
            }
            if query.isInvalid {
                Text(FiliusLocalization.t("packet.filter.invalid"))
                    .font(.caption2)
                    .foregroundStyle(Color.orange)
                    .accessibilityIdentifier("runtime.packet-exchange.filter.invalid")
            }
        }
    }

    private func filterConnection(of row: TopologyPacketMessageRow) {
        guard let text = TopologyPacketConnectionFilter.connectionQueryText(
            for: row,
            summaries: rowConnectionSummaries(for: row)
        ) else { return }
        filterText = text
        selectedRowID = row.id
    }

    private func canFilterConnection(of row: TopologyPacketMessageRow) -> Bool {
        TopologyPacketConnectionFilter.connectionQueryText(for: row, summaries: rowConnectionSummaries(for: row)) != nil
    }

    private func showOnNetwork(_ row: TopologyPacketMessageRow) {
        let path = packetLayerPath(row.exchangeIdentity, false)
        let endpoints = TopologyFramePathHighlight.cableEndpoints(in: path.steps)
        TopologyCableHighlightCenter.shared.show(endpoints, revealNetwork: true)
    }

    @ViewBuilder
    private func rowContextMenu(_ row: TopologyPacketMessageRow) -> some View {
        if canFilterConnection(of: row) {
            Button {
                filterConnection(of: row)
            } label: {
                Label(FiliusLocalization.t("packet.filter.connection"), systemImage: "line.3.horizontal.decrease.circle")
            }
        }
        Button {
            showOnNetwork(row)
        } label: {
            Label(FiliusLocalization.t("packet.highlight.showOnNetwork"), systemImage: "point.3.connected.trianglepath.dotted")
        }
    }

    private var exportButton: some View {
        Button {
            onExport(selectedInterfaceID)
        } label: {
            Label(FiliusLocalization.t("packet.export.action"), systemImage: "square.and.arrow.up")
        }
        .buttonStyle(.bordered)
        .lineLimit(1)
        .fixedSize()
        .disabled(tabs.isEmpty)
        .accessibilityIdentifier("runtime.packet-exchange.export")
    }

    private var resetButton: some View {
        Button(FiliusLocalization.t("ui.14c51ded6297")) {
            selectedRowID = nil
            onReset()
        }
        .buttonStyle(.bordered)
        .lineLimit(1)
        .fixedSize()
        .accessibilityIdentifier("runtime.packet-exchange.reset")
    }

    private var tabStrip: some View {
        ScrollView(.horizontal, showsIndicators: true) {
            HStack(spacing: 2) {
                ForEach(tabs) { tab in
                    Button {
                        selectedInterfaceID = tab.interfaceID
                        selectedRowID = nil
                    } label: {
                        HStack(spacing: 5) {
                            Text(tab.title)
                            Text(FiliusLocalization.t("runtime.eventCount", tab.eventCount))
                                .font(.caption2.monospacedDigit())
                                .padding(.horizontal, 5)
                                .background(Color.black.opacity(0.12), in: Capsule())
                        }
                        .font(.caption.weight(selectedInterfaceID == tab.interfaceID ? .semibold : .regular))
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(selectedInterfaceID == tab.interfaceID ? Color.white : Color(white: 0.82))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("runtime.packet-exchange.tab.\(tab.interfaceID.uuidString)")
                }
            }
        }
        .background(Color(white: 0.72))
        .frame(height: 30)
    }

    private var layerMenu: some View {
        Menu(FiliusLocalization.t("ui.1d9fe9b27d57")) {
            Toggle(FiliusLocalization.t("ui.ea9143ca7b0a"), isOn: $showsNetworkAccess)
            Toggle(FiliusLocalization.t("ui.c67e016dd31c"), isOn: $showsNetwork)
            Toggle(FiliusLocalization.t("ui.59666d91bfaa"), isOn: $showsTransport)
            Toggle(FiliusLocalization.t("ui.b5df59c2ea42"), isOn: $showsApplication)
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier("runtime.packet-exchange.layer-filter")
    }

    private var selectedRows: [TopologyPacketMessageRow] {
        let query = connectionQuery
        guard case .connection = query else {
            return TopologyPacketConnectionFilter.filter(layerFilteredRows, query: query, summaries: [:])
        }
        return TopologyPacketConnectionFilter.filter(
            layerFilteredRows,
            query: query,
            summaries: connectionSummaries
        )
    }

    private var layerFilteredRows: [TopologyPacketMessageRow] {
        rows.filter { row in
            guard row.trace.interfaceID == selectedInterfaceID else { return false }
            switch row.trace.layer {
            case .physical, .dataLink: return showsNetworkAccess
            case .network: return showsNetwork
            case .transport: return showsTransport
            case .application: return showsApplication
            }
        }
    }

    private var selectedRow: TopologyPacketMessageRow? {
        selectedRows.first(where: { $0.id == selectedRowID })
    }

    private var messageTable: some View {
        ScrollViewReader { proxy in
            ScrollView([.horizontal, .vertical]) {
                LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                    Section {
                        ForEach(selectedRows) { row in
                            Button {
                                selectedRowID = row.id
                            } label: {
                                packetRow(row)
                            }
                            .buttonStyle(.plain)
                            .simultaneousGesture(TapGesture(count: 2).onEnded { filterConnection(of: row) })
                            .contextMenu { rowContextMenu(row) }
                            .id(row.id)
                            .accessibilityIdentifier("runtime.packet-exchange.row.\(row.id)")
                        }
                    } header: {
                        packetHeader
                    }
                }
            }
            .background(Color(uiColor: .darkGray))
            .onChange(of: selectedRows.count) {
                guard autoscroll, let lastID = selectedRows.last?.id else { return }
                withAnimation(.none) { proxy.scrollTo(lastID, anchor: .bottom) }
            }
        }
        .accessibilityIdentifier("runtime.packet-exchange.table")
    }

    private var compactMessageList: some View {
        ScrollViewReader { proxy in
            List(selectedRows) { row in
                Button {
                    selectedRowID = row.id
                } label: {
                    compactPacketRow(row)
                }
                .buttonStyle(.plain)
                .simultaneousGesture(TapGesture(count: 2).onEnded { filterConnection(of: row) })
                .contextMenu { rowContextMenu(row) }
                .listRowInsets(EdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10))
                .listRowBackground(
                    selectedRowID == row.id
                        ? Color.yellow.opacity(0.35)
                        : TopologyPacketViewerColors.colors(for: row.trace.layer).background
                )
                .id(row.id)
                .accessibilityIdentifier("runtime.packet-exchange.compact-row.\(row.id)")
            }
            .listStyle(.plain)
            .onChange(of: selectedRows.count) {
                guard autoscroll, let lastID = selectedRows.last?.id else { return }
                withAnimation(.none) { proxy.scrollTo(lastID, anchor: .bottom) }
            }
        }
        .overlay(alignment: .topLeading) {
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement()
                .accessibilityIdentifier("runtime.packet-exchange.compact-list")
        }
    }

    private func compactPacketRow(_ row: TopologyPacketMessageRow) -> some View {
        let colors = TopologyPacketViewerColors.colors(for: row.trace.layer)
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(FiliusLocalization.t("runtime.rowNumber", String(row.number)))
                    .font(.caption.monospacedDigit())
                Text(TopologyPacketViewerFormatting.time(row.timeMilliseconds))
                    .font(.caption.monospacedDigit())
                Spacer()
                Label(row.protocolName, systemImage: "circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(colors.foreground)
            }
            Text("\(row.source) → \(row.destination)")
                .font(.subheadline.monospaced())
                .lineLimit(1)
            HStack(alignment: .firstTextBaseline) {
                Text(row.layerName)
                    .font(.caption.weight(.semibold))
                Text(row.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var packetHeader: some View {
        HStack(spacing: 0) {
            packetCell(FiliusLocalization.t("packet.column.number"), width: 40, header: true)
            packetCell(FiliusLocalization.t("packet.column.time"), width: 120, header: true)
            packetCell(FiliusLocalization.t("packet.column.source"), width: 180, header: true)
            packetCell(FiliusLocalization.t("packet.column.destination"), width: 180, header: true)
            packetCell(FiliusLocalization.t("packet.column.protocol"), width: 100, header: true)
            packetCell(FiliusLocalization.t("packet.column.layer"), width: 140, header: true)
            packetCell(FiliusLocalization.t("packet.column.details"), width: 500, header: true)
        }
        .background(Color(white: 0.86))
    }

    private func packetRow(_ row: TopologyPacketMessageRow) -> some View {
        let colors = TopologyPacketViewerColors.colors(for: row.trace.layer)
        return HStack(spacing: 0) {
            packetCell(String(row.number), width: 40)
            packetCell(TopologyPacketViewerFormatting.time(row.timeMilliseconds), width: 120)
            packetCell(row.source, width: 180)
            packetCell(row.destination, width: 180)
            packetCell(row.protocolName, width: 100)
            packetCell(row.layerName, width: 140)
            packetCell(row.detail, width: 500)
        }
        .foregroundStyle(colors.foreground)
        .background(selectedRowID == row.id ? Color.yellow.opacity(0.65) : colors.background)
        .frame(height: 25)
    }

    private func packetCell(_ value: String, width: CGFloat, header: Bool = false) -> some View {
        Text(value)
            .font(header ? .caption.weight(.semibold) : .caption.monospaced())
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, 4)
            .frame(width: width, height: header ? 25 : 20, alignment: .leading)
    }

    @ViewBuilder
    private var messageDetails: some View {
        if let row = selectedRow {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(FiliusLocalization.t("ui.9b360268f1d2"))
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(FiliusLocalization.t("runtime.rowNumber", String(row.number)))
                        .font(.caption.monospacedDigit())
                }
                headerDetails(title: FiliusLocalization.t("packet.headers.before"), fields: row.trace.beforeHeaders)
                headerDetails(
                    title: row.trace.beforeHeaders == row.trace.afterHeaders
                        ? FiliusLocalization.t("packet.headers.header")
                        : FiliusLocalization.t("packet.headers.after"),
                    fields: row.trace.afterHeaders
                )
                Text(FiliusLocalization.t("ui.df82b8ebf9db"))
                    .font(.caption.weight(.semibold))
                Text(row.trace.detail ?? "-")
                    .font(.caption.monospaced())
                    .lineLimit(2)
                Spacer(minLength: 0)
                HStack {
                    Button(FiliusLocalization.t("ui.6cfac5f97b7c")) {
                        presentedLayerPath = TopologyPresentedLayerPath(
                            title: FiliusLocalization.t("packet.path.local"),
                            path: packetLayerPath(row.exchangeIdentity, true)
                        )
                    }
                    Button(FiliusLocalization.t("ui.9a6d6e3c67ed")) {
                        presentedLayerPath = TopologyPresentedLayerPath(
                            title: FiliusLocalization.t("packet.path.visualization"),
                            path: packetLayerPath(row.exchangeIdentity, false)
                        )
                    }
                }
                .font(.caption2)
                .buttonStyle(.bordered)
                HStack {
                    if canFilterConnection(of: row) {
                        Button(FiliusLocalization.t("packet.filter.connection")) {
                            filterConnection(of: row)
                        }
                        .accessibilityIdentifier("runtime.packet-exchange.filter.connection")
                    }
                    Button(FiliusLocalization.t("packet.highlight.showOnNetwork")) {
                        showOnNetwork(row)
                    }
                    .accessibilityIdentifier("runtime.packet-exchange.show-on-network")
                }
                .font(.caption2)
                .buttonStyle(.bordered)
            }
            .padding(8)
            .background(TopologyPacketViewerColors.colors(for: row.trace.layer).background.opacity(0.82))
            .accessibilityIdentifier("runtime.packet-exchange.details")
        } else {
            VStack(spacing: 8) {
                Image(systemName: "cursorarrow.click.2")
                Text(FiliusLocalization.t("ui.d3dd5097b1a1"))
                    .font(.caption)
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .secondarySystemBackground))
        }
    }

    private func headerDetails(title: String, fields: [TopologyPacketHeaderField]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption.weight(.semibold))
            if fields.isEmpty {
                Text(FiliusLocalization.t("ui.fallback.none"))
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            } else {
                Text(fields.map { "\($0.name): \($0.value)" }.joined(separator: "\n"))
                    .font(.caption2.monospaced())
                    .lineLimit(4)
            }
        }
    }
}

struct TopologyLayerPathView: View {
    let title: String
    let path: TopologyPacketLayerPath
    @Environment(\.dismiss) private var dismiss
    @State private var selectedStepID: UInt64?

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                VStack(spacing: 8) {
                    layerLegend(compact: TopologyDenseLayoutPolicy.usesCompactPresentation(width: proxy.size.width))
                    if TopologyDenseLayoutPolicy.usesCompactPresentation(width: proxy.size.width) {
                        compactPathList
                    } else {
                        regularPathList
                    }
                    if let selected = path.steps.first(where: { $0.id == selectedStepID }) {
                        let compact = TopologyDenseLayoutPolicy.usesCompactPresentation(width: proxy.size.width)
                        layerPathDetails(selected, compact: compact)
                            .frame(maxHeight: compact ? 240 : 150)
                    }
                }
                .background(Color(white: 0.93))
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(FiliusLocalization.t("ui.44424b18700e")) { dismiss() }
                }
            }
        }
        .accessibilityIdentifier("runtime.layer-path.dialog")
    }

    private var regularPathList: some View {
        ScrollView([.horizontal, .vertical]) {
            LazyVStack(spacing: 6) {
                ForEach(path.steps) { step in
                    Button {
                        selectedStepID = step.id
                    } label: {
                        pathStep(step)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selectedStepID == step.id ? .isSelected : [])
                    .accessibilityIdentifier("runtime.layer-path.step.\(step.id)")
                }
            }
            .padding(10)
        }
    }

    private var compactPathList: some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 8) {
                ForEach(path.steps) { step in
                    Button {
                        selectedStepID = step.id
                    } label: {
                        compactPathStep(step)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selectedStepID == step.id ? .isSelected : [])
                    .accessibilityIdentifier("runtime.layer-path.step.\(step.id)")
                }
            }
            .padding(10)
        }
    }

    private func layerLegend(compact: Bool) -> some View {
        Group {
            if compact {
                ScrollView(.horizontal, showsIndicators: false) {
                    legendContent
                        .padding(.horizontal, 10)
                }
            } else {
                legendContent
            }
        }
        .padding(.top, 8)
    }

    private var legendContent: some View {
        HStack(spacing: 8) {
            Text(FiliusLocalization.t("ui.7cb2ae1e5c3e"))
                .font(.caption.weight(.semibold))
            ForEach(TopologyPacketTraceLayer.viewerLayers, id: \.rawValue) { layer in
                Text(TopologyPacketViewerFormatting.layerName(layer))
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .frame(height: 24)
                    .background(TopologyPacketViewerColors.colors(for: layer).background)
                    .foregroundStyle(TopologyPacketViewerColors.colors(for: layer).foreground)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
            }
        }
    }

    private func compactPathStep(_ step: TopologyPacketLayerPathStep) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(String(step.ordinal))
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .frame(width: 28, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(step.nodeName)
                        .font(.caption.weight(.semibold))
                    Text(step.interfaceName ?? FiliusLocalization.t("ui.fallback.none"))
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 6) {
                Text(TopologyPacketViewerFormatting.layerName(step.layer))
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(TopologyPacketViewerColors.colors(for: step.layer).background)
                    .foregroundStyle(TopologyPacketViewerColors.colors(for: step.layer).foreground)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                Text(TopologyPacketViewerFormatting.operationName(step.operation))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer(minLength: 0)
            }
            if let detail = step.detail, !detail.isEmpty {
                Text(detail)
                    .font(.caption2.monospaced())
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(selectedStepID == step.id ? Color.yellow.opacity(0.4) : Color.white)
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(selectedStepID == step.id ? Color.accentColor : Color.clear, lineWidth: 1)
        }
        .overlay(alignment: .bottom) {
            if step.beforeHeaders != step.afterHeaders && !step.beforeHeaders.isEmpty && !step.afterHeaders.isEmpty {
                Rectangle().fill(Color.orange).frame(height: 2)
            }
        }
    }

    private func pathStep(_ step: TopologyPacketLayerPathStep) -> some View {
        HStack(spacing: 6) {
            Text(String(step.ordinal))
                .font(.caption.monospacedDigit())
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(step.nodeName)
                    .font(.caption.weight(.semibold))
                Text(step.interfaceName ?? "lokal")
                    .font(.caption2.monospaced())
            }
            .frame(width: 180, alignment: .leading)

            ForEach(TopologyPacketTraceLayer.viewerLayers, id: \.rawValue) { layer in
                let active = layer.viewerGroup == step.layer.viewerGroup
                Text(active ? TopologyPacketViewerFormatting.operationName(step.operation) : "")
                    .font(.caption2.weight(active ? .semibold : .regular))
                    .frame(width: 135, height: 34)
                    .background(active
                        ? TopologyPacketViewerColors.colors(for: layer).background
                        : Color(white: 0.86))
                    .foregroundStyle(active
                        ? TopologyPacketViewerColors.colors(for: layer).foreground
                        : Color.gray)
                    .overlay {
                        RoundedRectangle(cornerRadius: 2)
                            .stroke(active ? Color.black.opacity(0.35) : Color.gray.opacity(0.22))
                    }
            }
            Text(step.detail ?? "")
                .font(.caption2.monospaced())
                .frame(width: 260, alignment: .leading)
                .lineLimit(2)
        }
        .padding(4)
        .background(selectedStepID == step.id ? Color.yellow.opacity(0.4) : Color.white)
        .overlay(alignment: .bottom) {
            if step.beforeHeaders != step.afterHeaders && !step.beforeHeaders.isEmpty && !step.afterHeaders.isEmpty {
                Rectangle().fill(Color.orange).frame(height: 2)
            }
        }
    }

    private func layerPathDetails(
        _ step: TopologyPacketLayerPathStep,
        compact: Bool
    ) -> some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 8) {
                Text(FiliusLocalization.t("runtime.layerTitle", step.nodeName))
                    .font(.caption.weight(.semibold))
                if compact {
                    headerColumn(FiliusLocalization.t("packet.headers.before"), step.beforeHeaders)
                    Image(systemName: "arrow.down")
                        .foregroundStyle(step.beforeHeaders == step.afterHeaders ? Color.secondary : Color.orange)
                    headerColumn(FiliusLocalization.t("packet.headers.after"), step.afterHeaders)
                    layerPathDetailText(step)
                } else {
                    HStack(alignment: .top, spacing: 16) {
                        headerColumn(FiliusLocalization.t("packet.headers.before"), step.beforeHeaders)
                        Image(systemName: "arrow.right")
                            .foregroundStyle(step.beforeHeaders == step.afterHeaders ? Color.secondary : Color.orange)
                        headerColumn(FiliusLocalization.t("packet.headers.after"), step.afterHeaders)
                        layerPathDetailText(step)
                    }
                }
            }
            .padding(8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .systemBackground))
        .accessibilityIdentifier("runtime.layer-path.details")
    }

    private func layerPathDetailText(_ step: TopologyPacketLayerPathStep) -> some View {
        VStack(alignment: .leading) {
            Text(FiliusLocalization.t("ui.dd86b1252be2"))
                .font(.caption.weight(.semibold))
            Text(step.detail ?? "—")
                .font(.caption2.monospaced())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func headerColumn(_ title: String, _ fields: [TopologyPacketHeaderField]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption.weight(.semibold))
            Text(fields.isEmpty ? "â€”" : fields.map { "\($0.name): \($0.value)" }.joined(separator: "\n"))
                .font(.caption2.monospaced())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

enum TopologyPacketViewerFormatting {
    static func time(_ milliseconds: UInt64) -> String {
        String(format: "%.3f s", Double(milliseconds) / 1_000.0)
    }

    static func layerName(_ layer: TopologyPacketTraceLayer) -> String {
        switch layer.viewerGroup {
        case .dataLink: return FiliusLocalization.t("packet.layer.dataLink")
        case .network: return FiliusLocalization.t("packet.layer.network")
        case .transport: return FiliusLocalization.t("packet.layer.transport")
        case .application: return FiliusLocalization.t("packet.layer.application")
        case .physical: return FiliusLocalization.t("packet.layer.physical")
        }
    }

    static func operationName(_ operation: TopologyPacketTraceOperation) -> String {
        switch operation {
        case .created: return FiliusLocalization.t("packet.operation.created")
        case .sent: return FiliusLocalization.t("packet.operation.sent")
        case .received: return FiliusLocalization.t("packet.operation.received")
        case .forwarded: return FiliusLocalization.t("packet.operation.forwarded")
        case .accepted: return FiliusLocalization.t("packet.operation.accepted")
        case .dropped: return FiliusLocalization.t("packet.operation.dropped")
        case .rewritten: return FiliusLocalization.t("packet.operation.rewritten")
        case .retransmitted: return FiliusLocalization.t("packet.operation.retransmitted")
        case .compatibilityAdapter: return FiliusLocalization.t("packet.operation.compatibilityAdapter")
        }
    }
}

enum TopologyPacketViewerColors {
    static func colors(for layer: TopologyPacketTraceLayer) -> (foreground: Color, background: Color) {
        switch layer.viewerGroup {
        case .physical, .dataLink:
            return (.black, Color(red: 0.9, green: 0.9, blue: 0.9))
        case .network:
            return (.black, Color(red: 0.3, green: 1.0, blue: 0.3))
        case .transport:
            return (.black, .cyan)
        case .application:
            return (.white, .blue)
        }
    }
}

extension TopologyPacketTraceLayer {
    static let viewerLayers: [TopologyPacketTraceLayer] = [.dataLink, .network, .transport, .application]

    var viewerGroup: TopologyPacketTraceLayer {
        self == .physical ? .dataLink : self
    }
}

// MARK: - Redesign: bottom panel (Figma R2)

enum FiliusExchangeViewMode: Hashable {
    case timeline, list
}

/// One nested envelope of a packet: Ethernet frame, IP packet, TCP segment, application data.
struct FiliusPacketEnvelope: Equatable {
    let layer: FiliusLayer
    let title: String
    let summary: String
}

enum FiliusPacketEnvelopes {
    /// Builds the envelopes from the steps a packet took at one device, outermost first.
    /// Only layers the packet really has are returned: ARP has no IP layer, ICMP no L4.
    static func envelopes(steps: [TopologyPacketLayerPathStep]) -> [FiliusPacketEnvelope] {
        var fieldsByLayer: [FiliusLayer: [TopologyPacketHeaderField]] = [:]
        for step in steps {
            let layer = filiusLayer(step.layer)
            for field in step.beforeHeaders + step.afterHeaders
            where !(fieldsByLayer[layer] ?? []).contains(where: { $0.name == field.name }) {
                fieldsByLayer[layer, default: []].append(field)
            }
        }
        return [FiliusLayer.dataLink, .network, .transport, .application].compactMap { layer in
            guard let fields = fieldsByLayer[layer], !fields.isEmpty else { return nil }
            return envelope(layer: layer, fields: fields)
        }
    }

    static func filiusLayer(_ layer: TopologyPacketTraceLayer) -> FiliusLayer {
        switch layer {
        case .physical, .dataLink: .dataLink
        case .network: .network
        case .transport: .transport
        case .application: .application
        }
    }

    private static func value(_ names: [String], _ fields: [TopologyPacketHeaderField]) -> String? {
        names.lazy.compactMap { name in fields.last(where: { $0.name == name })?.value }.first
    }

    private static func arrow(_ from: String?, _ to: String?) -> String? {
        guard from != nil || to != nil else { return nil }
        return "\(from ?? "?") → \(to ?? "?")"
    }

    private static func envelope(layer: FiliusLayer, fields: [TopologyPacketHeaderField]) -> FiliusPacketEnvelope {
        let kind = value(["kind"], fields)?.uppercased()
        let used: Set<String>
        var parts: [String] = []
        let title: String
        switch layer {
        case .dataLink:
            title = FiliusLocalization.t("exchange.envelope.frame")
            used = ["sourceMAC", "senderMAC", "destinationMAC", "targetMAC"]
            parts.append(arrow(value(["sourceMAC", "senderMAC"], fields), value(["destinationMAC", "targetMAC"], fields)) ?? "")
        case .network:
            let isARP = kind == "ARP" || fields.contains { $0.name == "targetMAC" || $0.name == "operation" }
            let name = isARP ? "ARP" : (kind?.contains("ICMP") == true || value(["protocol"], fields) == "1") ? "ICMP" : "IP"
            title = FiliusLocalization.t("exchange.envelope.packet", name)
            used = ["senderIP", "receiverIP", "targetIP", "ttl", "kind", "protocol", "operation", "senderMAC", "targetMAC"]
            if let operation = value(["operation"], fields) { parts.append(operation) }
            parts.append(arrow(value(["senderIP"], fields), value(["receiverIP", "targetIP"], fields)) ?? "")
            if let ttl = value(["ttl"], fields) { parts.append("TTL \(ttl)") }
        case .transport:
            let isUDP = kind == "UDP" || value(["protocol"], fields) == "17"
            title = FiliusLocalization.t(isUDP ? "exchange.envelope.datagram" : "exchange.envelope.segment", isUDP ? "UDP" : "TCP")
            used = ["sourcePort", "destinationPort", "flags", "kind", "protocol"]
            if let ports = arrow(value(["sourcePort"], fields), value(["destinationPort"], fields)) {
                parts.append(FiliusLocalization.t("exchange.envelope.ports", ports))
            }
            if let flags = value(["flags"], fields), !flags.isEmpty { parts.append(flags) }
        case .application, .physical:
            title = kind.map { $0.count <= 5 ? $0 : FiliusLocalization.t("exchange.envelope.application") }
                ?? FiliusLocalization.t("exchange.envelope.application")
            used = ["kind"]
        }
        let rest = fields.filter { !used.contains($0.name) }.map { "\($0.name): \($0.value)" }
        let summary = (parts.filter { !$0.isEmpty } + rest).joined(separator: " · ")
        return FiliusPacketEnvelope(layer: layer, title: title, summary: summary)
    }
}

extension TopologyLayeredExchangeWindow {
    fileprivate var modernBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            modernHeader
            if !modernCollapsed { modernContent }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, modernCollapsed ? 18 : 14)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.packet-exchange.window")
    }

    @ViewBuilder private var modernContent: some View {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    modernLayerChips
                    connectionFilterField.frame(minWidth: 260)
                    exportButton
                    resetButton
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        modernLayerChips
                        Spacer(minLength: 8)
                        exportButton
                        resetButton
                    }
                    connectionFilterField
                }
                // Narrow window: the chips scroll.
                VStack(alignment: .leading, spacing: 8) {
                    ScrollView(.horizontal, showsIndicators: false) { modernLayerChips }
                    HStack(spacing: 8) {
                        Spacer(minLength: 0)
                        exportButton
                        resetButton
                    }
                    connectionFilterField
                }
            }
            .font(.caption)
            if tabs.isEmpty {
                ContentUnavailableView(
                    FiliusLocalization.t("packet.exchange.empty"),
                    systemImage: "network.slash",
                    description: Text(FiliusLocalization.t("ui.8b89cad34fa9"))
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                if tabs.count > 1 { modernTabStrip }
                switch viewMode {
                case .timeline:
                    modernTimeline
                    modernPacketDetail
                case .list:
                    let layout = horizontalSizeClass == .compact
                        ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
                    layout {
                        messageTable
                        Divider()
                        messageDetails.frame(width: horizontalSizeClass == .compact ? nil : 290)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: FiliusTheme.Radius.button, style: .continuous))
                }
            }
    }

    private var modernHeader: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 12) {
                modernTitleBlock
                Spacer(minLength: 8)
                modernViewModePicker
                modernCloseButton
            }
            // Narrow window: the view switch moves below the title.
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 12) {
                    modernTitleBlock
                    Spacer(minLength: 0)
                    modernCloseButton
                }
                modernViewModePicker
            }
        }
    }

    private var modernTitleBlock: some View {
            VStack(alignment: .leading, spacing: 2) {
                Text(FiliusLocalization.t("ui.69c4593fb91f"))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(FiliusTheme.ink)
                HStack(spacing: 6) {
                    if let modernAccessory { modernAccessory }
                    Text(FiliusLocalization.plural("exchange.packetCount", count: selectedRows.count))
                        .font(.footnote)
                        .foregroundStyle(FiliusTheme.secondaryText)
                }
            }
    }

    private var modernViewModePicker: some View {
            Picker(FiliusLocalization.t("exchange.view"), selection: $viewMode) {
                Text(FiliusLocalization.t("exchange.view.timeline")).tag(FiliusExchangeViewMode.timeline)
                Text(FiliusLocalization.t("exchange.view.list")).tag(FiliusExchangeViewMode.list)
            }
            .pickerStyle(.segmented)
            .fixedSize()
            .accessibilityIdentifier("runtime.packet-exchange.view-mode")
    }

    private var modernCloseButton: some View {
            Button(action: onClose) {
                Label(FiliusLocalization.t("ui.44424b18700e"), systemImage: "xmark")
            }
            .buttonStyle(LabeledIconButtonStyle())
            .accessibilityIdentifier("runtime.packet-exchange.close")
    }

    private var modernLayerChips: some View {
        HStack(spacing: 6) {
            layerChip(.dataLink, "exchange.layer.link", $showsNetworkAccess)
            layerChip(.network, "exchange.layer.network", $showsNetwork)
            layerChip(.transport, "exchange.layer.transport", $showsTransport)
            layerChip(.application, "exchange.layer.application", $showsApplication)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("runtime.packet-exchange.layer-filter")
    }

    private func layerChip(_ layer: FiliusLayer, _ key: String, _ isOn: Binding<Bool>) -> some View {
        Button { isOn.wrappedValue.toggle() } label: {
            HStack(spacing: 6) {
                FiliusLayerBadge(layer: layer)
                Text(FiliusLocalization.t(key)).font(.footnote.weight(.semibold))
            }
            .fixedSize()
            .foregroundStyle(layer.color)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(layer.color.opacity(0.12), in: Capsule())
            .opacity(isOn.wrappedValue ? 1 : 0.4)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
        .accessibilityIdentifier("runtime.packet-exchange.layer.\(layer.badge)")
    }

    private var modernTabStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(tabs) { tab in
                    let selected = selectedInterfaceID == tab.interfaceID
                    Button {
                        selectedInterfaceID = tab.interfaceID
                        selectedRowID = nil
                    } label: {
                        Text("\(tab.title) · \(tab.eventCount)")
                            .font(.footnote.weight(selected ? .semibold : .regular))
                            .foregroundStyle(selected ? Color.white : FiliusTheme.ink)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(selected ? FiliusTheme.ink : FiliusTheme.ink.opacity(0.07), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("runtime.packet-exchange.tab.\(tab.interfaceID.uuidString)")
                }
            }
        }
    }

    // MARK: Timeline

    private var modernTimeline: some View {
        // Evenly spaced in capture order, so packets sent in the same millisecond stay apart.
        let rows = selectedRows
        let positions = Dictionary(uniqueKeysWithValues: rows.enumerated().map { ($1.id, $0) })
        let last = max(1, rows.count - 1)
        let selectedIndex = rows.firstIndex(where: { $0.id == selectedRowID })
        return VStack(spacing: 4) {
            GeometryReader { proxy in
                let width = max(1, proxy.size.width - 8)
                let x: (TopologyPacketMessageRow) -> CGFloat = { row in
                    rows.count == 1 ? proxy.size.width / 2 : 4 + width * CGFloat(positions[row.id] ?? 0) / CGFloat(last)
                }
                ZStack(alignment: .topLeading) {
                    Canvas { context, size in
                        context.fill(Path(roundedRect: CGRect(x: 0, y: size.height / 2 - 2, width: size.width, height: 4), cornerRadius: 2),
                                     with: .color(.black.opacity(0.08)))
                        for row in rows {
                            let rect = CGRect(x: x(row) - 3, y: size.height / 2 - 12, width: 6, height: 24)
                            context.fill(Path(roundedRect: rect, cornerRadius: 3),
                                         with: .color(FiliusPacketEnvelopes.filiusLayer(row.trace.layer).color))
                        }
                    }
                    if let selectedIndex {
                        let px = x(rows[selectedIndex])
                        Rectangle().fill(FiliusTheme.ink).frame(width: 2, height: 40).position(x: px, y: proxy.size.height / 2)
                        Circle().fill(FiliusTheme.ink).frame(width: 12, height: 12).position(x: px, y: proxy.size.height / 2 - 22)
                    }
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                    guard !rows.isEmpty else { return }
                    let nearest = rows.min { abs(x($0) - drag.location.x) < abs(x($1) - drag.location.x) }
                    if let nearest, nearest.id != selectedRowID { selectedRowID = nearest.id }
                })
            }
            .frame(height: 48)
            .accessibilityElement()
            .accessibilityLabel(FiliusLocalization.t("exchange.view.timeline"))
            .accessibilityValue(selectedIndex.map { FiliusLocalization.t("runtime.rowNumber", String(rows[$0].number)) } ?? FiliusLocalization.t("ui.d3dd5097b1a1"))
            .accessibilityAdjustableAction { direction in
                guard !rows.isEmpty else { return }
                let current = selectedIndex ?? (direction == .increment ? -1 : rows.count)
                let next = min(rows.count - 1, max(0, current + (direction == .increment ? 1 : -1)))
                selectedRowID = rows[next].id
            }
            .accessibilityIdentifier("runtime.packet-exchange.timeline")

            if let first = rows.first, let final = rows.last {
                HStack {
                    Text(TopologyPacketViewerFormatting.time(first.timeMilliseconds))
                    Spacer()
                    Text(TopologyPacketViewerFormatting.time(final.timeMilliseconds))
                }
                .font(.caption2.monospaced())
                .foregroundStyle(FiliusTheme.secondaryText)
            }
        }
    }

    @ViewBuilder
    private var modernPacketDetail: some View {
        if let row = selectedRow {
            let steps = packetLayerPath(row.exchangeIdentity, true).steps
            HStack(alignment: .top, spacing: 20) {
                // Scrolls when wrapped MAC addresses make it taller than the panel (11-inch portrait).
                ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text(FiliusLocalization.t("exchange.packet.title", String(row.number)))
                        .font(.title2.weight(.bold))
                        .foregroundStyle(FiliusTheme.ink)
                    Text(row.detail)
                        .font(.subheadline)
                        .foregroundStyle(FiliusTheme.secondaryText)
                        .lineLimit(3)
                    Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                        detailRow("exchange.detail.route", "\(row.source) → \(row.destination)")
                        detailRow("exchange.detail.time", TopologyPacketViewerFormatting.time(row.timeMilliseconds))
                        detailRow("exchange.detail.layer", "\(row.layerName) · \(row.protocolName)")
                    }
                    HStack(spacing: 8) {
                        Button {
                            presentedLayerPath = TopologyPresentedLayerPath(
                                title: FiliusLocalization.t("packet.path.visualization"),
                                path: packetLayerPath(row.exchangeIdentity, false)
                            )
                        } label: {
                            Label(FiliusLocalization.t("exchange.showPath"), systemImage: "point.3.connected.trianglepath.dotted")
                        }
                        Button { showOnNetwork(row) } label: {
                            Label(FiliusLocalization.t("packet.highlight.showOnNetwork"), systemImage: "scope")
                        }
                        .accessibilityIdentifier("runtime.packet-exchange.show-on-network")
                        if canFilterConnection(of: row) {
                            Button { filterConnection(of: row) } label: {
                                Label(FiliusLocalization.t("packet.filter.connection"), systemImage: "line.3.horizontal.decrease.circle")
                            }
                            .accessibilityIdentifier("runtime.packet-exchange.filter.connection")
                        }
                    }
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(.bordered)
                    .tint(FiliusTheme.ink)
                }
                .frame(width: 300, alignment: .leading)
                }
                .frame(width: 300)

                ScrollView {
                    FiliusEnvelopeStack(envelopes: FiliusPacketEnvelopes.envelopes(steps: steps.isEmpty ? [] : steps))
                }
                .accessibilityIdentifier("runtime.packet-exchange.envelopes")
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .accessibilityIdentifier("runtime.packet-exchange.details")
        } else {
            VStack(spacing: 8) {
                Image(systemName: "hand.tap")
                Text(FiliusLocalization.t("exchange.selectHint")).font(.footnote)
            }
            .foregroundStyle(FiliusTheme.secondaryText)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func detailRow(_ key: String, _ value: String) -> some View {
        GridRow {
            Text(FiliusLocalization.t(key))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(FiliusTheme.secondaryText)
            Text(value)
                .font(.footnote.monospaced())
                .foregroundStyle(FiliusTheme.ink)
                // Full MAC addresses wrap at the arrow instead of being cut (issue 56).
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
    }
}

/// Nested coloured boxes, one per layer, outermost first.
struct FiliusEnvelopeStack: View {
    let envelopes: [FiliusPacketEnvelope]

    var body: some View {
        if let first = envelopes.first {
            box(first, rest: Array(envelopes.dropFirst()))
        }
    }

    private func box(_ envelope: FiliusPacketEnvelope, rest: [FiliusPacketEnvelope]) -> AnyView {
        AnyView(
            VStack(alignment: .leading, spacing: 8) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        title(envelope)
                        Spacer(minLength: 12)
                        summary(envelope)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        title(envelope)
                        summary(envelope)
                    }
                }
                if let next = rest.first {
                    box(next, rest: Array(rest.dropFirst()))
                }
            }
            .padding(10)
            .background(envelope.layer.color.opacity(0.08), in: RoundedRectangle(cornerRadius: FiliusTheme.Radius.node, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: FiliusTheme.Radius.node, style: .continuous)
                    .strokeBorder(envelope.layer.color.opacity(0.5), lineWidth: 1.5)
            }
            .accessibilityElement(children: .combine)
        )
    }

    private func title(_ envelope: FiliusPacketEnvelope) -> some View {
        HStack(spacing: 8) {
            FiliusLayerBadge(layer: envelope.layer)
            Text(envelope.title)
                .font(.footnote.weight(.bold))
                .foregroundStyle(envelope.layer.color)
        }
        .fixedSize()
    }

    private func summary(_ envelope: FiliusPacketEnvelope) -> some View {
        Text(envelope.summary)
            .font(.caption.monospaced())
            .foregroundStyle(FiliusTheme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }
}
