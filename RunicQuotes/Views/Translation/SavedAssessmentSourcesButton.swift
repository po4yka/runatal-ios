//
//  SavedAssessmentSourcesButton.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import SwiftUI

/// Keeps the displayed saved assessment fixed while its source sheet is open.
struct SavedAssessmentSourcesButton: View {
    let artifact: TranslationResult?
    @State private var selection: Selection?

    private struct Selection: Identifiable {
        let id = UUID()
        let artifact: TranslationResult
    }

    var body: some View {
        Group {
            if let artifact {
                Button {
                    self.selection = Selection(artifact: artifact)
                } label: {
                    Text("Saved assessment & sources")
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("saved_assessment_sources_button")
            }
        }
        .sheet(item: self.$selection) { selection in
            let selectedArtifact = selection.artifact
            TranslationProvenanceDetailSheet(
                provenance: selectedArtifact.provenance,
                assessmentDisclosure: "Recorded evidence: \(selectedArtifact.evidenceTier.displayName). Saved engine \(selectedArtifact.engineVersion), dataset \(selectedArtifact.datasetVersion). This assessment has not been rechecked by the current engine.",
            )
        }
    }
}
