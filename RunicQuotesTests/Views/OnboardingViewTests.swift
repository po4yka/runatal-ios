//
//  OnboardingViewTests.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

@testable import RunicQuotes
import Testing

@MainActor
@Suite(.serialized, .tags(.viewModel))
struct OnboardingViewTests {
    @Test
    func completionRequiresASuccessfulSave() throws {
        let repository = TestPreferencesRepository()
        let failure = TestError(message: "Cannot save")
        repository.saveResult = .failure(failure)
        var completions = 0
        let view = OnboardingView { completions += 1 }

        #expect(throws: failure) {
            try view.finish(script: .cirth, repository: repository)
        }
        #expect(completions == 0)
        #expect(try repository.snapshot().selectedScript == .elder)

        repository.saveResult = .success(())
        try view.finish(script: .cirth, repository: repository)
        #expect(completions == 1)
        #expect(try repository.snapshot().selectedScript == .cirth)
    }
}
