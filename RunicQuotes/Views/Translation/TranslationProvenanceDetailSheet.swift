//
//  TranslationProvenanceDetailSheet.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import SwiftUI

struct TranslationProvenanceDetailSheet: View {
    let provenance: [TranslationProvenanceEntry]
    var assessmentDisclosure: String?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme

    var body: some View {
        NavigationStack {
            ScrollView {
                TranslationSourceList(provenance: self.provenance, assessmentDisclosure: self.assessmentDisclosure)
                    .padding(DesignTokens.Spacing.lg)
                    .frame(maxWidth: 600, alignment: .leading)
                    .frame(maxWidth: .infinity)
            }
            .foregroundStyle(self.palette.textPrimary)
            .background(self.palette.background.ignoresSafeArea())
            .navigationTitle(self.assessmentDisclosure == nil ? "Sources" : "Saved result sources")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { self.dismiss() }
                    }
                }
        }
        .tint(self.palette.accent)
        #if os(iOS)
            .presentationDetents(self.dynamicTypeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        #endif
    }

    private var palette: AppThemePalette {
        .themed(self.runicTheme, for: self.colorScheme)
    }
}

struct TranslationSourceList: View {
    let provenance: [TranslationProvenanceEntry]
    var assessmentDisclosure: String?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
            if let assessmentDisclosure {
                Text(assessmentDisclosure)
                    .font(.callout)
                    .accessibilityIdentifier("saved_assessment_disclosure")
                Divider()
            }
            if self.provenance.isEmpty {
                Text("No sources were recorded for this result.")
                    .foregroundStyle(self.palette.textSecondary)
            }
            ForEach(self.provenance.enumerated(), id: \.offset) { index, entry in
                if index > 0 { Divider() }
                self.source(entry)
            }
        }
    }

    private func source(_ entry: TranslationProvenanceEntry) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text(entry.role)
                .font(.footnote.weight(.medium))
                .foregroundStyle(self.palette.textSecondary)
            Text(entry.label)
                .font(.system(.title2, design: .serif))
                .accessibilityAddTraits(.isHeader)
            if let work = entry.sourceWork, work != entry.label {
                Text(work)
                    .font(.body.italic())
            }
            if let detail = entry.detail {
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(self.palette.textSecondary)
            }
            if let destination = entry.url.flatMap(SourceLink.url) {
                Link(destination: destination) {
                    Label(entry.sourceID == "internal_heuristics" ? "About the project" : "Open source", systemImage: "arrow.up.right")
                        .foregroundStyle(self.palette.accent)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(entry.sourceID == "internal_heuristics" ? "About the project" : "Open \(entry.label)")
            }
            Text(entry.licenseNote ?? entry.license)
                .font(.footnote)
                .foregroundStyle(self.palette.textSecondary)
                .textSelection(.enabled)
            DisclosureGroup {
                self.metadataRows(for: entry)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, DesignTokens.Spacing.sm)
            } label: {
                Text("Source details")
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                    .accessibilityLabel("Source details for \(entry.label)")
            }
        }
    }

    private var palette: AppThemePalette {
        .themed(self.runicTheme, for: self.colorScheme)
    }

    private func metadataRows(for entry: TranslationProvenanceEntry) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            self.metadataRow(title: "Source ID", value: entry.sourceID)
            if let referenceID = entry.referenceID {
                self.metadataRow(title: "Reference", value: referenceID)
            }
            if let attestationStatus = entry.attestationStatus?.rawValue {
                self.metadataRow(title: "Attestation", value: attestationStatus.replacingOccurrences(of: "_", with: " "))
            }
            if let grammaticalClass = entry.grammaticalClass {
                self.metadataRow(title: "Grammar", value: grammaticalClass)
            }
            if let historicalStage = entry.historicalStage {
                self.metadataRow(title: "Stage", value: historicalStage)
            }
            if let lemmaAuthorityID = entry.lemmaAuthorityID {
                self.metadataRow(title: "Lemma ID", value: lemmaAuthorityID)
            }
            if let regressionID = entry.regressionID {
                self.metadataRow(title: "Regression", value: regressionID)
            }
            if let url = entry.url {
                self.metadataRow(title: "URL", value: url)
            }
        }
    }

    private func metadataRow(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
            Text(title)
                .font(DesignTokens.Typography.metadata)
                .foregroundStyle(self.palette.textSecondary)
            Text(value)
                .font(DesignTokens.Typography.callout)
                .foregroundStyle(self.palette.textSecondary)
                .textSelection(.enabled)
        }
    }
}

#Preview {
    TranslationProvenanceDetailSheet(
        provenance: [
            TranslationProvenanceEntry(
                sourceID: "zoega-1910",
                referenceID: "entry-1",
                label: "Zoega Old Icelandic Dictionary",
                role: "Lexicon",
                license: "Public domain",
                sourceWork: "A Concise Dictionary of Old Icelandic",
                licenseNote: nil,
                attestationStatus: .attested,
                lemmaAuthorityID: "zoega-1",
                grammaticalClass: "noun",
                historicalStage: "Old Norse",
                regressionID: nil,
                detail: "Bundled lexical source used for the selected term.",
                url: "https://example.com",
            ),
        ],
    )
}
