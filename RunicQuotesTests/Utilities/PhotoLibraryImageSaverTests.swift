//
//  PhotoLibraryImageSaverTests.swift
//  RunicQuotes
//
//  Created by Claude on 08.10.26.
//

import Foundation
import Photos
@testable import RunicQuotes
import Testing

@MainActor
@Suite(.tags(.utility))
struct PhotoLibraryImageSaverTests {
    @Test
    func saveAlertUsesOnlyKnownMessages() {
        let diagnostic = NSError(domain: "Photos", code: 1, userInfo: [NSLocalizedDescriptionKey: "Private path /library/card.png"])
        let message = PhotoLibraryImageSaveError.message(for: diagnostic)
        #expect(message == "Photos could not save this image. Try again or share the image.")
        let denied = PhotoLibraryImageSaveError.accessDenied
        #expect(PhotoLibraryImageSaveError.message(for: denied) == denied.errorDescription)
        let oversized = PhotoLibraryImageSaveError.renderingFailed
        #expect(PhotoLibraryImageSaveError.message(for: oversized) == "The quote could not fit in an image. Use Share to send the text or shorten the quote.")
    }

    @Test
    func authorizedSaveWritesImageAndAwaitsCompletion() async throws {
        let imageData = Data([0x89, 0x50, 0x4E, 0x47])
        var writtenData: Data?
        var writeCompleted = false
        let saver = PhotoLibraryImageSaver(
            requestAuthorization: { .authorized },
            writeImage: { data in
                await Task.yield()
                writtenData = data
                writeCompleted = true
            },
        )

        try await saver.save(imageData)

        #expect(writtenData == imageData)
        #expect(writeCompleted)
    }

    @Test(arguments: [
        PHAuthorizationStatus.denied,
        .restricted,
        .notDetermined,
        .limited,
    ])
    func unauthorizedSaveThrowsWithoutWriting(status: PHAuthorizationStatus) async {
        var didWrite = false
        let saver = PhotoLibraryImageSaver(
            requestAuthorization: { status },
            writeImage: { _ in didWrite = true },
        )

        await #expect(throws: PhotoLibraryImageSaveError.accessDenied) {
            try await saver.save(Data([0x89]))
        }
        #expect(!didWrite)
    }

    @Test
    func writeFailurePropagatesToCaller() async {
        let saver = PhotoLibraryImageSaver(
            requestAuthorization: { .authorized },
            writeImage: { _ in throw TestWriteError.failed },
        )

        await #expect(throws: TestWriteError.failed) {
            try await saver.save(Data([0x89]))
        }
    }
}

private enum TestWriteError: Error {
    case failed
}
