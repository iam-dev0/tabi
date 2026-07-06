import WidgetKit
import SwiftUI
import Foundation

/// A single timeline entry feeding the subscription widgets.
///
/// Carries the precomputed ``WidgetSnapshot`` produced by the app (via
/// `WidgetRefresher`) and persisted into the shared App Group through
/// ``WidgetDataStore``. The widget views render purely from this snapshot —
/// they never touch SwiftData or the `Subscription` model.
struct SubEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

/// Timeline provider that drives all subscription widget families.
///
/// The provider reads the latest snapshot the app saved into the App Group.
/// If no snapshot exists yet (fresh install, widget added before first launch,
/// or a decode failure) it gracefully falls back to ``WidgetSnapshot/placeholder``
/// so the widget always has something glanceable to show.
struct SubProvider: TimelineProvider {

    /// How long before WidgetKit is asked to rebuild the timeline.
    /// Roughly one hour keeps totals and "days until renewal" reasonably fresh
    /// without burning the system's widget refresh budget.
    private static let refreshInterval: TimeInterval = 60 * 60

    /// Synchronous, instant placeholder used while the real snapshot loads
    /// and in the widget gallery preview.
    func placeholder(in context: Context) -> SubEntry {
        SubEntry(date: Date(), snapshot: .placeholder)
    }

    /// Provides a single representative entry for transient UI (gallery,
    /// preview). Uses the live snapshot when available so the gallery reflects
    /// the user's real data; otherwise shows the placeholder.
    func getSnapshot(in context: Context, completion: @escaping (SubEntry) -> Void) {
        let snapshot = context.isPreview
            ? (WidgetDataStore.load() ?? .placeholder)
            : (WidgetDataStore.load() ?? .placeholder)
        completion(SubEntry(date: Date(), snapshot: snapshot))
    }

    /// Builds the timeline: a single entry from the latest persisted snapshot,
    /// with a refresh scheduled ~1 hour out. The app additionally reloads
    /// timelines eagerly after any add/edit/delete/import, so this interval is
    /// just a safety net to keep relative dates current.
    func getTimeline(in context: Context, completion: @escaping (Timeline<SubEntry>) -> Void) {
        let now = Date()
        let snapshot = WidgetDataStore.load() ?? .placeholder
        let entry = SubEntry(date: now, snapshot: snapshot)

        let nextRefresh = now.addingTimeInterval(Self.refreshInterval)
        let timeline = Timeline(entries: [entry], policy: .after(nextRefresh))
        completion(timeline)
    }
}
