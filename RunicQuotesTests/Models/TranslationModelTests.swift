//
//  TranslationModelTests.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Foundation
@testable import RunicQuotes
import Testing

@Suite(.tags(.model))
struct TranslationRequestAndResultTests {
    @Test
    func translationRequestDefaultsToPrimaryOptions() {
        let request = TranslationRequest(sourceText: "wolf", script: .elder)

        #expect(request.fidelity == .strict)
        #expect(request.youngerVariant == .longBranch)
        #expect(request.sourceLanguage == .english)
        #expect(request.evidenceCap == .fullDataset)
    }

    @Test(arguments: [
        (TranslationResolutionStatus.attested, TranslationSupportLevel.supported, TranslationEvidenceTier.attested),
        (TranslationResolutionStatus.reconstructed, TranslationSupportLevel.supported, TranslationEvidenceTier.reconstructed),
        (TranslationResolutionStatus.approximated, TranslationSupportLevel.partial, TranslationEvidenceTier.approximate),
        (TranslationResolutionStatus.unavailable, TranslationSupportLevel.unsupported, TranslationEvidenceTier.unsupported),
    ])
    func translationResultDefaultsMatchResolutionStatus(
        resolutionStatus: TranslationResolutionStatus,
        supportLevel: TranslationSupportLevel,
        evidenceTier: TranslationEvidenceTier,
    ) {
        let result = TestSupport.makeTranslationResult(
            glyphOutput: resolutionStatus == .unavailable ? "" : "ᛏᛖᛋᛏ",
            resolutionStatus: resolutionStatus,
            supportLevel: nil,
            evidenceTier: nil,
        )

        #expect(result.supportLevel == supportLevel)
        #expect(result.evidenceTier == evidenceTier)
    }

    @Test
    func translationResultAvailabilityAndPrimaryEvidenceUseStructuredFields() {
        let provenance = [
            TranslationProvenanceEntry(
                sourceID: "onp",
                referenceID: "ref",
                label: "ONP",
                role: "lexicon",
                license: "public",
                sourceWork: "Dictionary",
                licenseNote: nil,
                attestationStatus: .attested,
                lemmaAuthorityID: "ONP:1",
                grammaticalClass: "noun",
                historicalStage: "OLD_NORSE",
                regressionID: nil,
                detail: "detail",
                url: nil,
            ),
        ]
        let result = TestSupport.makeTranslationResult(
            glyphOutput: "ᛏᛖᛋᛏ",
            provenance: provenance,
        )

        #expect(result.isAvailable)
        #expect(result.primaryEvidenceLabel == "ONP")
        #expect(result.primaryProvenance?.detail == "detail")
    }

    @Test
    func translationScriptNameMapsScriptsToDatasetNames() {
        #expect(RunicScript.elder.translationScriptName == "ELDER_FUTHARK")
        #expect(RunicScript.younger.translationScriptName == "YOUNGER_FUTHARK")
        #expect(RunicScript.cirth.translationScriptName == "CIRTH")
    }
}

@Suite(.tags(.model))
struct TranslationRecordTests {
    @Test
    func corruptMetadataCannotSilentlyChangeTheCachedTranslation() throws {
        let fields: [ReferenceWritableKeyPath<TranslationRecord, String>] = [
            \.scriptRaw, \.fidelityRaw, \.derivationKindRaw, \.historicalStageRaw,
            \.resolutionStatusRaw, \.supportLevelRaw, \.evidenceTierRaw, \.inputLanguageRaw,
        ]
        for field in fields {
            let record = try TranslationRecord(result: TestSupport.makeTranslationResult(), quoteID: UUID())
            record[keyPath: field] = "UNKNOWN"
            #expect(throws: TranslationRecordError.invalidMetadata) { try record.decodedResult() }
        }
    }

    @Test(arguments: [Double.infinity, -Double.infinity, Double.nan])
    func nonFiniteConfidenceInvalidatesTheCachedTranslation(confidence: Double) throws {
        let record = try TranslationRecord(result: TestSupport.makeTranslationResult(), quoteID: UUID())
        record.confidence = confidence
        #expect(throws: TranslationRecordError.invalidMetadata) { try record.decodedResult() }
    }

    @Test
    func makeCacheKeyIncludesVersioningInputs() throws {
        let quoteID = try #require(UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"))

        let key = TranslationRecord.makeCacheKey(
            quoteID: quoteID,
            script: .younger,
            fidelity: .strict,
            requestedVariant: YoungerFutharkVariant.shortTwig.rawValue,
            engineVersion: "engine",
            datasetVersion: "dataset",
        )

        #expect(key == "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee|Younger Futhark|STRICT|SHORT_TWIG|engine|dataset")
    }

    @Test
    func recordRoundTripsStructuredResult() throws {
        let quoteID = UUID()
        let result = TestSupport.makeTranslationResult(
            script: .younger,
            fidelity: .readable,
            normalizedForm: "ulfR",
            diplomaticForm: "u·l·f·R",
            glyphOutput: "ᚢᛚᚠᛦ",
            requestedVariant: YoungerFutharkVariant.shortTwig.rawValue,
            notes: ["note"],
            unresolvedTokens: ["signal"],
            attestationRefs: ["ref-1"],
            userFacingWarnings: ["warning"],
        )

        let record = try TranslationRecord(result: result, quoteID: quoteID)

        #expect(record.quoteID == quoteID)
        #expect(record.script == RunicScript.younger)
        #expect(record.fidelity == TranslationFidelity.readable)
        #expect(record.requestedVariant == YoungerFutharkVariant.shortTwig)
        #expect(try record.decodedResult().glyphOutput == "ᚢᛚᚠᛦ")
        #expect(try record.decodedResult().notes == ["note"])
        #expect(try record.decodedResult().unresolvedTokens == ["signal"])
        #expect(try record.decodedResult().attestationRefs == ["ref-1"])
        #expect(try record.decodedResult().userFacingWarnings == ["warning"])
    }
}

@Suite(.tags(.model))
struct TranslationOptionTests {
    @Test
    func selectionIdentifiersMatchPersistedValues() {
        #expect(TranslationMode.allCases.map(\.id) == ["TRANSLITERATE", "TRANSLATE"])
        #expect(TranslationFidelity.allCases.map(\.id) == ["STRICT", "READABLE", "DECORATIVE"])
        #expect(TranslationSourceLanguage.allCases.map(\.id) == ["ENGLISH", "UNSUPPORTED"])
        #expect(TranslationEvidenceCap.allCases.map(\.id) == ["FULL_DATASET", "ATTESTED_ONLY"])
        #expect(YoungerFutharkVariant.allCases.map(\.id) == ["LONG_BRANCH", "SHORT_TWIG"])
    }

    @Test
    func evidenceIdentifiersDistinguishResultAndInventoryStatuses() {
        #expect(TranslationResolutionStatus.allCases.map(\.id) == ["ATTESTED", "RECONSTRUCTED", "APPROXIMATED", "UNAVAILABLE"])
        #expect(TranslationEvidenceTier.allCases.map(\.id) == ["ATTESTED", "RECONSTRUCTED", "APPROXIMATE", "UNSUPPORTED"])
        #expect(TranslationSupportLevel.allCases.map(\.id) == ["SUPPORTED", "PARTIAL", "UNSUPPORTED"])
        #expect(TranslationAttestationStatus.allCases.map(\.id) == ["ATTESTED", "RECONSTRUCTED", "FALLBACK"])
        #expect(TranslationInventoryKind.allCases.map(\.id) == ["ATTESTED_FORMULA", "APPROVED_RECONSTRUCTION", "READABLE_PARAPHRASE", "DECORATIVE_FALLBACK"])
        #expect(TranslationDerivationKind.allCases.map(\.id) == ["GOLD_EXAMPLE", "PHRASE_TEMPLATE", "TOKEN_COMPOSED", "SEQUENCE_TRANSCRIPTION"])
        #expect(HistoricalStage.allCases.map(\.id) == ["OLD_NORSE", "PROTO_NORSE", "EREBOR_ENGLISH", "MODERN_ENGLISH", "MIXED_HISTORICAL_AND_MODERN"])
    }

    @Test
    func selectionLabelsDescribeModesLanguagesAndRuneVariants() {
        #expect(TranslationMode.allCases.map(\.displayName) == ["Transliterate", "Translate"])
        #expect(TranslationFidelity.allCases.map(\.displayName) == ["Strict", "Readable", "Decorative"])
        #expect(TranslationSourceLanguage.allCases.map(\.displayName) == ["English", "Unsupported"])
        #expect(YoungerFutharkVariant.allCases.map(\.displayName) == ["Long-branch", "Short-twig"])
    }

    @Test
    func evidenceLabelsExplainApproximationsAndMixedSpelling() {
        #expect(TranslationResolutionStatus.allCases.map(\.displayName) == ["Attested", "Reconstructed", "Approximation", "Unavailable"])
        #expect(TranslationEvidenceTier.allCases.map(\.displayName) == ["Attested", "Reconstructed", "Approximate", "Unsupported"])
        #expect(TranslationSupportLevel.allCases.map(\.displayName) == ["Supported", "Partial", "Unsupported"])
        #expect(TranslationDerivationKind.allCases.map(\.displayName) == ["Gold example", "Phrase template", "Token composed", "Sequence transcription"])
        #expect(HistoricalStage.allCases.map(\.displayName) == ["Old Norse", "Proto-Norse", "Erebor English", "Modern English", "Historical forms and modern spelling"])
    }
}
