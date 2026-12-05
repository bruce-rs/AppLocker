import CoreNFC
import CryptoKit

/// Reads an NFC tag's hardware ID and returns its SHA-256 hash, used as the key that
/// unlocks turning blocking off. Works with blank stickers/cards; nothing is written to the tag.
final class NFCKeyScanner: NSObject, NFCTagReaderSessionDelegate {
    enum ScanError: LocalizedError {
        case unavailable
        case unsupportedTag
        case wrongTag
        case alreadyRegistered

        var errorDescription: String? {
            switch self {
            case .unavailable: "This device can't read NFC tags."
            case .unsupportedTag: "This tag isn't supported. Try a different NFC sticker or card."
            case .wrongTag: "That's not one of your registered tags."
            case .alreadyRegistered: "This tag is already registered."
            }
        }
    }

    static var isAvailable: Bool { NFCTagReaderSession.readingAvailable }

    static func isCancellation(_ error: Error) -> Bool {
        (error as? NFCReaderError)?.code == .readerSessionInvalidationErrorUserCanceled
    }

    private var session: NFCTagReaderSession?
    private var continuation: CheckedContinuation<String, Error>?
    private var accepted: Set<String>?
    private var rejected: Set<String> = []
    private var successMessage = ""
    private var describe: ((String) -> String)?

    /// Shows the system NFC sheet and returns the scanned tag's hash.
    /// - Parameters:
    ///   - accepted: When set, any other tag fails with `ScanError.wrongTag`.
    ///   - rejected: Tags that fail with `ScanError.alreadyRegistered`.
    ///   - describe: Builds the success message from the scanned tag's hash, replacing `successMessage`.
    func scan(
        prompt: String,
        successMessage: String,
        accepted: Set<String>? = nil,
        rejected: Set<String> = [],
        describe: ((String) -> String)? = nil
    ) async throws -> String {
        guard Self.isAvailable else { throw ScanError.unavailable }
        finish(.failure(CancellationError()))  // A previous scan still pending, if any.

        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            self.accepted = accepted
            self.rejected = rejected
            self.successMessage = successMessage
            self.describe = describe

            // No select identifiers given means "use everything listed in Info.plist".
            let session = NFCTagReaderSession(
                configuration: .init(pollingOption: [.iso14443, .iso15693]),
                delegate: self,
                queue: .main
            )
            self.session = session
            session.alertMessage = prompt
            session.begin()
        }
    }

    // MARK: NFCTagReaderSessionDelegate (called on the main queue, see `queue: .main`)

    nonisolated func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {}

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        MainActor.assumeIsolated { finish(.failure(error)) }
    }

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        MainActor.assumeIsolated {
            guard tags.count == 1, let tag = tags.first else {
                session.alertMessage = "Hold only one tag near the iPhone."
                session.restartPolling()
                return
            }
            Task { await read(tag, in: session) }
        }
    }

    // MARK: Private

    private func read(_ tag: NFCTag, in session: NFCTagReaderSession) async {
        do {
            try await session.connect(to: tag)
        } catch {
            session.invalidate(errorMessage: "Couldn't read the tag. Try again.")
            finish(.failure(error))
            return
        }

        guard let identifier = Self.identifier(of: tag) else {
            session.invalidate(errorMessage: ScanError.unsupportedTag.localizedDescription)
            finish(.failure(ScanError.unsupportedTag))
            return
        }

        let hash = Self.hash(identifier)
        let failure: ScanError? = if let accepted, !accepted.contains(hash) {
            .wrongTag
        } else if rejected.contains(hash) {
            .alreadyRegistered
        } else {
            nil
        }
        if let failure {
            session.invalidate(errorMessage: failure.localizedDescription)
            finish(.failure(failure))
            return
        }

        session.alertMessage = describe?(hash) ?? successMessage
        session.invalidate()
        finish(.success(hash))
    }

    /// Resumes the pending scan once; later calls (e.g. the invalidation after success) are ignored.
    private func finish(_ result: Result<String, Error>) {
        continuation?.resume(with: result)
        continuation = nil
        session = nil
    }

    private static func identifier(of tag: NFCTag) -> Data? {
        switch tag {
        case .miFare(let tag): tag.identifier
        case .iso15693(let tag): tag.identifier
        case .iso7816(let tag): tag.identifier
        case .feliCa(let tag): tag.currentIDm
        @unknown default: nil
        }
    }

    private static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
