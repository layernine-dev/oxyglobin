// Writes the text in a picture, one line for each line of it. Uses Vision, so nothing leaves the Mac.
// A program of its own, because this can take seconds and hundreds of megabytes, which are gone when it ends.
import Foundation
import Vision

func readPicture(_ path: String) {
    // Whatever the user does goes first.
    setpriority(PRIO_PROCESS, 0, 10)

    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = true
    // The languages of the user go first, and others are noticed.
    let known = (try? request.supportedRecognitionLanguages()) ?? []
    let wanted = Locale.preferredLanguages.compactMap { language in
        known.first { $0 == language } ?? known.first { $0.prefix(2) == language.prefix(2) }
    }
    if !wanted.isEmpty { request.recognitionLanguages = wanted }
    request.automaticallyDetectsLanguage = true

    do {
        try VNImageRequestHandler(url: URL(fileURLWithPath: path)).perform([request])
    } catch {
        FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
        exit(1)
    }
    for line in request.results ?? [] {
        if let best = line.topCandidates(1).first { print(best.string) }
    }
}
