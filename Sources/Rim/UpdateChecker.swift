import AppKit
import Observation

/// Asks GitHub once a day whether a newer release exists. It only tells the user; it never downloads or installs.
@MainActor
@Observable
final class UpdateChecker {
    static let shared = UpdateChecker(
        currentVersion: Bundle.main.shortVersion,
        isEnabled: { GestureConfiguration.shared.checksForUpdates },
        fetchLatest: fetchLatestTag
    )

    enum Status { case idle, checking, upToDate, failed }

    static let downloadPage = URL(string: "https://github.com/jsluvdog/rim/releases/latest")!
    private nonisolated static let latestRelease = URL(string: "https://api.github.com/repos/jsluvdog/rim/releases/latest")!
    private static let checkInterval: TimeInterval = 24 * 60 * 60
    private static let lastCheckKey = "glide_last_update_check"
    private static let availableVersionKey = "glide_available_version"

    private(set) var status = Status.idle
    /// The newer version, such as "1.2.0", or nil.
    private(set) var availableVersion: String? {
        didSet {
            defaults.set(availableVersion, forKey: Self.availableVersionKey)
            if availableVersion != oldValue { onAvailabilityChange?() }
        }
    }
    @ObservationIgnored var onAvailabilityChange: (() -> Void)?

    @ObservationIgnored let currentVersion: String
    @ObservationIgnored private let isEnabled: () -> Bool
    @ObservationIgnored private let fetchLatest: () async throws -> String
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var timer: Timer?

    init(
        currentVersion: String, isEnabled: @escaping () -> Bool, fetchLatest: @escaping () async throws -> String,
        defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init
    ) {
        self.currentVersion = currentVersion
        self.isEnabled = isEnabled
        self.fetchLatest = fetchLatest
        self.defaults = defaults
        self.now = now
        // The saved version may be the one that is running now
        if isEnabled(), let saved = defaults.string(forKey: Self.availableVersionKey), Self.isNewer(saved, than: currentVersion) {
            availableVersion = saved
        }
    }

    func start() {
        // Hourly, so a Mac that was asleep or offline when the check was due catches up
        timer = Timer.scheduledTimer(withTimeInterval: 60 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.checkIfDue() }
        }
        timer?.tolerance = 5 * 60
        Task { await checkIfDue() }
    }

    func settingChanged() {
        if isEnabled() {
            Task { await checkIfDue() }
        } else {
            availableVersion = nil
            status = .idle
        }
    }

    func checkIfDue() async {
        guard isEnabled() else { return }
        if let last = defaults.object(forKey: Self.lastCheckKey) as? Date {
            let age = now().timeIntervalSince(last)
            if age >= 0, age < Self.checkInterval { return } // a negative age means the clock was set back
        }
        await check(isAutomatic: true)
    }

    /// Checks right away.
    func checkNow() async { await check(isAutomatic: false) }

    private func check(isAutomatic: Bool) async {
        guard status != .checking else { return }
        status = .checking
        do {
            let tag = try await fetchLatest()
            guard let version = Self.version(fromTag: tag) else { throw URLError(.cannotParseResponse) }
            if isAutomatic && !isEnabled() { // turned off while checking
                status = .idle
                return
            }
            defaults.set(now(), forKey: Self.lastCheckKey)
            availableVersion = Self.isNewer(version, than: currentVersion) ? version : nil
            status = .upToDate
        } catch {
            NSLog("[Rim] Update check failed: \(error.localizedDescription)")
            status = isAutomatic ? .idle : .failed
        }
    }

    func openDownloadPage() { NSWorkspace.shared.open(Self.downloadPage) }

    /// "v1.2.0" → "1.2.0". Nil unless it is a plain version number.
    nonisolated static func version(fromTag tag: String) -> String? {
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        guard version.count <= 20, (1...4).contains(parts.count),
              parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }) else { return nil }
        return version
    }

    nonisolated static func isNewer(_ version: String, than other: String) -> Bool {
        let a = version.split(separator: ".").map { Int($0) ?? 0 }, b = other.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    private nonisolated static func fetchLatestTag() async throws -> String {
        struct Release: Decodable { let tag_name: String }
        var request = URLRequest(url: latestRelease, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Rim", forHTTPHeaderField: "User-Agent") // GitHub requires one; say nothing about this Mac
        let session = URLSession(configuration: .ephemeral) // no cookies or cache
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(Release.self, from: data).tag_name
    }
}
