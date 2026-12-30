// SpreadPaper/Services/ImageSearch.swift

import Foundation

/// Results of one search, growing page by page as the user scrolls.
@Observable
final class ImageSearch {
    enum Phase: Equatable {
        /// Ready for the next page.
        case idle
        case loading
        /// Every result is in the list.
        case finished
        /// Holds what the user reads.
        case failed(String)
    }

    private(set) var images: [OnlineImage] = []
    private(set) var phase: Phase = .idle

    /// Widest photo to insist on. Few are wider, even for a row of large displays.
    static let widthRange = 1920...4000

    /// Pages that may come back with nothing usable before the search gives up.
    private static let emptyPageLimit = 5

    /// Waits before asking a busy provider again.
    private let retryDelays: [Duration]

    private var provider: any ImageProvider
    private var query = ""
    private var minimumWidth = widthRange.lowerBound
    private var cursor: String?
    private var task: Task<Void, Never>?

    init(provider: any ImageProvider = ImageProviders.all[0], retryDelays: [Duration] = [.seconds(3)]) {
        self.provider = provider
        self.retryDelays = retryDelays
    }

    /// Width a photo needs to cover displays that span `canvas` points. Tall
    /// arrangements ask for more, because a 3:2 photo has to reach their full height.
    static func minimumWidth(forCanvas canvas: CGSize) -> Int {
        let needed = max(canvas.width, canvas.height * 1.5)
        return min(max(Int(needed), widthRange.lowerBound), widthRange.upperBound)
    }

    /// Drops the current results and fetches the first page for `query`.
    func start(_ query: String, minimumWidth: Int, provider: (any ImageProvider)? = nil) {
        task?.cancel()
        if let provider { self.provider = provider }
        self.query = query
        self.minimumWidth = minimumWidth
        images = []
        cursor = nil
        fetch()
    }

    /// Fetches the next page when the tile for `image` is one of the last few.
    func loadMore(after image: OnlineImage) {
        guard phase == .idle, images.suffix(12).contains(image) else { return }
        fetch()
    }

    /// Asks again for the page that failed.
    func retry() {
        guard case .failed = phase else { return }
        fetch()
    }

    func cancel() {
        task?.cancel()
    }

    /// Returns once the running fetch is done.
    func settled() async {
        await task?.value
    }

    private func fetch() {
        phase = .loading
        task = Task {
            do {
                try await appendNextPage()
            } catch {
                // A newer search owns the state once this one is cancelled.
                guard !Task.isCancelled else { return }
                phase = .failed(Self.message(for: error, provider: provider.name))
            }
        }
    }

    /// Adds the next page that has something new in it.
    private func appendNextPage() async throws {
        for _ in 0..<Self.emptyPageLimit {
            let page = try await nextPage()
            try Task.checkCancellation()

            let known = Set(images.map(\.id))
            let fresh = page.images.filter { !known.contains($0.id) }
            images += fresh
            cursor = page.next

            if page.next == nil { break }
            if !fresh.isEmpty {
                phase = .idle
                return
            }
        }
        phase = .finished
    }

    private func nextPage() async throws -> ImagePage {
        for delay in retryDelays {
            do {
                return try await provider.search(query, minimumWidth: minimumWidth, cursor: cursor)
            } catch ImageProviderError.busy {
                try await Task.sleep(for: delay)
            }
        }
        return try await provider.search(query, minimumWidth: minimumWidth, cursor: cursor)
    }

    static func message(for error: any Error, provider: String) -> String {
        if (error as? ImageProviderError) == .busy {
            return "\(provider) can't take more searches right now. Try again later, or search for something you looked for before."
        }
        if let code = (error as? URLError)?.code, code == .notConnectedToInternet || code == .networkConnectionLost {
            return "You're offline. Connect to the internet, then try again."
        }
        return "\(provider) can't be reached right now. Try again later."
    }
}
