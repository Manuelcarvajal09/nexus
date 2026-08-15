import Foundation
import CoreData

/// Permanent board of pinned items (never touched by 30-day retention).
/// Entity description lives in `StorageService.managedObjectModel`.
@objc(Pinboard)
final class Pinboard: NSManagedObject {
    @NSManaged var name: String
    @NSManaged var colorHex: String
    @NSManaged var createdAt: Date
    @NSManaged var emoji: String?
    @NSManaged var sortOrder: Int32
    @NSManaged var items: NSSet?
}

extension Pinboard: Identifiable {
    public var id: NSManagedObjectID { objectID }
}

extension Pinboard {
    static let availableColors: [String] = [
        "#FF3B30", "#FF9500", "#FFCC00", "#34C759", "#00C7BE", "#32ADE6",
        "#007AFF", "#5856D6", "#AF52DE", "#FF2D55", "#8E8E93", "#A2845E",
        "#D8B273", "#B8943C", "#00A6FF", "#7C4DFF",
        "#FF4D8D", "#00C853", "#FF6D00", "#00BCD4"
    ]

    static let suggestedEmoji: [String] = [
        "📌", "⭐️", "🔥", "💡", "🎯", "📎", "🗂️", "🎨", "🚀", "❤️"
    ]

    /// Emoji-prefixed label used wherever the board name is shown.
    var displayName: String {
        if let emoji, !emoji.isEmpty { return "\(emoji) \(name)" }
        return name
    }
}
