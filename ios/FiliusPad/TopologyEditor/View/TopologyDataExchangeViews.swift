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

    @State private var selectedInterfaceID: UUID?
    @State private var selectedRowID: UInt64?
    @State private var showsNetworkAccess = true
    @State private var showsNetwork = true
    @State private var showsTransport = true
    @State private var showsApplication = true
    @State private var autoscroll = true
    @State private var presentedLayerPath: TopologyPresentedLayerPath?
    @State private var filterText = ""

    init(
        tabs: [TopologyPacketCaptureTab],
        rows: [TopologyPacketMessageRow],
        packetLayerPath: @escaping (TopologyPacketCaptureIdentity, Bool) -> TopologyPacketLayerPath,
        onReset: @escaping () -> Void,
        onExport: @escaping (UUID?) -> Void,
        onClose: @escaping () -> Void
    ) {
        self.tabs = tabs
        self.rows = rows
        self.packetLayerPath = packetLayerPath
        self.onReset = onReset
        self.onExport = onExport
        self.onClose = onClose
        _selectedInterfaceID = State(initialValue: tabs.first?.interfaceID)
    }

    var body: some View {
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
        .disabled(tabs.isEmpty)
        .accessibilityIdentifier("runtime.packet-exchange.export")
    }

    private var resetButton: some View {
        Button(FiliusLocalization.t("ui.14c51ded6297")) {
            selectedRowID = nil
            onReset()
        }
        .buttonStyle(.bordered)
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
