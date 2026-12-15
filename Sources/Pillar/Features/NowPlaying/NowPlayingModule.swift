import AppKit
import PillarCore

/// Tracks Apple Music and Spotify through their distributed playback notifications (event-driven,
/// no permission needed to *observe*). Controls and artwork need the user to allow Automation.
@MainActor
final class NowPlayingModule: NSObject, PillarModule {
    let descriptor = ModuleDescriptor(
        id: "nowplaying", name: "Now Playing", systemImage: "music.note",
        summary: "Apple Music and Spotify: track info, controls and progress. Controls need Automation permission.")

    static let activityID = "nowplaying"
    private let store: NowPlayingStore
    private var context: ModuleContext?
    private let names = [NowPlayingParser.appleMusicNotification, NowPlayingParser.spotifyNotification]

    init(store: NowPlayingStore) {
        self.store = store
        super.init()
    }

    func start(context: ModuleContext) {
        self.context = context
        for name in names {
            DistributedNotificationCenter.default().addObserver(
                self, selector: #selector(playerChanged(_:)), name: NSNotification.Name(name), object: nil,
                suspensionBehavior: .deliverImmediately)
        }
    }

    func stop() {
        DistributedNotificationCenter.default().removeObserver(self)
        context?.activities.end(id: Self.activityID)
        store.update(track: nil)
        context = nil
    }

    @objc private func playerChanged(_ note: Notification) {
        guard let context, let source = NowPlayingParser.source(forNotification: note.name.rawValue) else { return }
        let info = note.userInfo as? [String: Any] ?? [:]
        guard let track = NowPlayingParser.parse(source: source, userInfo: info) else {
            if store.track?.source == source {
                store.update(track: nil)
                context.activities.end(id: Self.activityID)
            }
            return
        }
        let previousKey = store.track.map { $0.trackID ?? $0.title }
        let changed = previousKey != (track.trackID ?? track.title)
        // Pressing play (or resuming after a pause) also pops the small player, like a track change.
        let resumed = track.isPlaying && store.track?.isPlaying != true
        store.update(track: track)
        if track.isPlaying && (changed || resumed) { context.presentMedia() }
        context.activities.upsert(Activity(
            id: Self.activityID, title: track.title, subtitle: track.artist.isEmpty ? nil : track.artist,
            iconSystemName: track.isPlaying ? "music.note" : "pause.fill",
            progress: nil, priority: .normal,
            state: track.isPlaying ? .active : .paused))
    }
}
