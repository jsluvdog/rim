import Foundation

/// Scrubs the playback position of whichever app is currently playing media.
///
/// macOS 15.4+ refuses now-playing reads from third-party apps, so the position is read once per slide through
/// Apple's own `osascript`. Seeking uses the MediaRemote command directly.
final class PlaybackPositionController {
    static let shared = PlaybackPositionController(
        read: NowPlayingReader.read,
        seek: { SystemActionController.shared.seek(to: $0) }
    )

    struct Info: Decodable, Equatable {
        var id: String?
        var duration: Double
        var elapsed: Double
        var rate: Double
        var timestamp: Double? // when `elapsed` was measured, seconds since 1970
        var canSeek: Bool
    }

    struct Progress {
        /// Position within the track (0...1).
        var fraction: Float
        /// Position in units of one full-edge slide, for evenly spaced haptic ticks.
        var slideUnits: Float
    }

    /// A full-edge slide covers the whole track, or at most this many seconds of longer media.
    static let maxSlideSpan: Double = 300
    private static let seekInterval: TimeInterval = 0.25
    private static let minimumChange: Double = 0.5

    private struct Session {
        let info: Info
        let maxPosition: Double
        let span: Double
        var position: Double
        var sentPosition: Double
    }

    private struct LastSeek {
        let info: Info
        let position: Double
        let time: Double
    }

    private let read: () -> Info?
    private let seek: (Double) -> Void
    private let readQueue = DispatchQueue(label: "rim.nowplaying", qos: .userInteractive)
    private let queue = DispatchQueue(label: "rim.scrub", qos: .userInteractive)

    // Confined to queue
    private var generation = 0
    private var session: Session?
    private var earlyDelta: Double = 0 // movement that arrives before the position has been read
    private var hasEnded = false
    private var isSeekScheduled = false
    private var lastSeek: LastSeek?

    init(read: @escaping () -> Info?, seek: @escaping (Double) -> Void) {
        self.read = read
        self.seek = seek
    }

    func begin() {
        queue.async { [self] in
            generation += 1
            session = nil
            earlyDelta = 0
            hasEnded = false
            let current = generation
            readQueue.async { [self] in
                let info = read()
                queue.async { [self] in
                    guard current == generation, let info else { return }
                    start(with: info)
                }
            }
        }
    }

    /// Moves by a fraction of a full-edge slide. Returns nil while nothing seekable is known to be playing.
    func adjust(by delta: Float) -> Progress? {
        queue.sync {
            guard session != nil else {
                earlyDelta += Double(delta)
                return nil
            }
            move(by: Double(delta))
            scheduleSeek()
            return session.map {
                Progress(fraction: Float($0.position / $0.maxPosition), slideUnits: Float($0.position / $0.span))
            }
        }
    }

    /// Finger lifted: apply the final position.
    func end() {
        queue.async { [self] in
            hasEnded = true
            sendSeekIfNeeded()
        }
    }

    private func start(with info: Info) {
        // Stop one second short so reaching the end doesn't skip to the next track
        let maxPosition = info.duration - 1
        guard info.canSeek, info.duration.isFinite, maxPosition > 0 else { return }
        let position = min(max(currentPosition(of: info), 0), maxPosition)
        session = Session(
            info: info,
            maxPosition: maxPosition,
            span: min(info.duration, Self.maxSlideSpan),
            position: position,
            sentPosition: position
        )
        move(by: earlyDelta)
        if hasEnded { sendSeekIfNeeded() } else { scheduleSeek() }
    }

    private func currentPosition(of info: Info) -> Double {
        let now = Date().timeIntervalSince1970
        // Some players don't report a new position after a seek. If the report is unchanged, continue from our own seek.
        if let last = lastSeek, last.info == info {
            return last.position + (now - last.time) * info.rate
        }
        return info.elapsed + (info.timestamp.map { now - $0 } ?? 0) * info.rate
    }

    private func move(by delta: Double) {
        guard var current = session else { return }
        current.position = min(max(current.position + delta * current.span, 0), current.maxPosition)
        session = current
    }

    /// Seeks right away, then at most once per interval while the finger keeps moving.
    private func scheduleSeek() {
        guard !isSeekScheduled, sendSeekIfNeeded() else { return }
        isSeekScheduled = true
        queue.asyncAfter(deadline: .now() + Self.seekInterval) { [self] in
            isSeekScheduled = false
            scheduleSeek()
        }
    }

    @discardableResult
    private func sendSeekIfNeeded() -> Bool {
        guard let current = session, abs(current.position - current.sentPosition) >= Self.minimumChange else { return false }
        session?.sentPosition = current.position
        lastSeek = LastSeek(info: current.info, position: current.position, time: Date().timeIntervalSince1970)
        seek(current.position)
        return true
    }
}

/// Reads the system-wide now-playing item through `osascript`, which macOS still allows to do so.
enum NowPlayingReader {
    private static let script = """
    ObjC.import('Foundation');
    $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework/').load;
    const request = $.NSClassFromString('MRNowPlayingRequest');
    const item = request.localNowPlayingItem;
    let result = null;
    if (!item.isNil()) {
      const info = item.nowPlayingInfo;
      const get = key => {
        const value = info.valueForKey('kMRMediaRemoteNowPlayingInfo' + key);
        return value.isNil() ? null : ObjC.unwrap(value);
      };
      const commands = request.localSupportedCommands;
      let canSeek = false;
      for (let i = 0; i < commands.count; i++) {
        const command = commands.objectAtIndex(i);
        if (Number(command.command) === 24 && Boolean(command.isEnabled)) canSeek = true;
      }
      const timestamp = get('Timestamp');
      const id = [get('ContentItemIdentifier'), get('Title')].join('|');
      result = { id, duration: get('Duration') || 0, elapsed: get('ElapsedTime') || 0, rate: get('PlaybackRate') || 0,
                 timestamp: timestamp ? timestamp.getTime() / 1000 : null, canSeek };
    }
    JSON.stringify(result);
    """

    static func read() -> PlaybackPositionController.Info? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-l", "JavaScript", "-e", script]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }

        let timeout = DispatchWorkItem { process.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 2, execute: timeout)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        timeout.cancel()
        return try? JSONDecoder().decode(PlaybackPositionController.Info.self, from: data)
    }
}
