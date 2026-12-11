import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct TopologyConnectionPortPickerSheet: View {
    let node: TopologyNode
    let availablePortIDs: Set<UUID>
    let isSourceSelection: Bool
    let onSelect: (UUID) -> Void
    let onCancel: () -> Void

    var body: some View {
        NavigationStack {
            List {
                if availablePorts.isEmpty {
                    ContentUnavailableView(
                        FiliusLocalization.t("editor.ports.empty"),
                        systemImage: "cable.connector.slash",
                        description: Text(FiliusLocalization.t("ui.f04d50fc4d2a"))
                    )
                } else {
                    ForEach(availablePorts) { port in
                        Button {
                            onSelect(port.id)
                        } label: {
                            HStack {
                                Text(port.label)
                                Spacer()
                                Text(FiliusLocalization.t("ui.fb95c39327b4"))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityIdentifier("connection.port.\(port.id.uuidString)")
                    }
                }
            }
            .navigationTitle(FiliusLocalization.t(isSourceSelection ? "ui.1d6129e131f3" : "ui.052fb67185d7"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(FiliusLocalization.t("ui.07af7cb30fca")) { onCancel() }
                }
            }
        }
        .accessibilityIdentifier("connection.portPicker")
    }

    private var availablePorts: [TopologyPortMetadata] {
        node.ports.filter { availablePortIDs.contains($0.id) }
    }
}
