import Foundation

/// A history record reduced to what the retention policy needs: its timestamp
/// and a stable id, so the pruning decision stays a pure function unit-testable
/// without SwiftData. Generic over the id type (UUID in tests, SwiftData's
/// PersistentIdentifier in the app) since only Hashable is required.
struct HistoryStamp<ID: Hashable>: Equatable {
    let id: ID
    let date: Date
}

/// Decides which history records to keep given two optional limits:
/// - `keepCount`: keep at most the newest N records (0 = no count limit).
/// - `keepDays`: keep records newer than N days (0 = no age limit).
///
/// When both are set, BOTH must hold (the stricter of the two wins). Ties on
/// timestamp are broken by insertion order: later entries in the input array
/// are treated as newer, so a batch added in one instant keeps its tail.
enum HistoryRetention {
    /// Returns the subset of `stamps` ids that should be kept.
    static func keptIDs<ID: Hashable>(
        _ stamps: [HistoryStamp<ID>], keepCount: Int, keepDays: Int, now: Date = Date()
    ) -> Set<ID> {
        guard !stamps.isEmpty else { return Set<ID>() }

        let hasCount = keepCount > 0
        let hasDays = keepDays > 0
        guard hasCount || hasDays else { return Set(stamps.map(\.id)) }

        // Rank by date descending; for equal dates, later array position = newer.
        let ranked = stamps.enumerated().sorted { a, b in
            if a.element.date == b.element.date { return a.offset > b.offset }
            return a.element.date > b.element.date
        }

        var keep: Set<ID>
        if hasCount {
            keep = Set(ranked.prefix(keepCount).map(\.element.id))
        } else {
            keep = Set(stamps.map(\.id))
        }

        if hasDays {
            let cutoff = now.addingTimeInterval(-Double(keepDays) * 86_400)
            for stamp in stamps where stamp.date < cutoff {
                keep.remove(stamp.id)
            }
        }
        return keep
    }
}
