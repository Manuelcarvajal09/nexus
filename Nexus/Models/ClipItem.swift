import Foundation
import CoreData

enum ClipItemType: String, Codable, CaseIterable {
    case text
    case url
    case image
    case file

    var symbolName: String {
        switch self {
        case .text: return "doc.text"
        case .url: return "link"
        case .image: return "photo"
        case .file: return "doc"
        }
    }

    var displayName: String {
        switch self {
        case .text: return "Texto"
        case .url: return "URL"
        case .image: return "Imagen"
        case .file: return "Archivo"
        }
    }
}

/// Clipboard history entry. Core Data model defined programmatically in
/// `StorageService.managedObjectModel` (the Command Line Tools toolchain
/// cannot expand SwiftData's @Model macro, so Nexus uses Core Data —
/// SwiftData's underlying store — with the same local database layout).
@objc(ClipItem)
final class ClipItem: NSManagedObject {
    @NSManaged var contentHash: String
    @NSManaged var createdAt: Date
    @NSManaged var typeRaw: String
    @NSManaged var textContent: String?
    @NSManaged var imageData: Data?
    @NSManaged var sourceAppName: String?
    @NSManaged var sourceAppBundleID: String?
    @NSManaged var pinboard: Pinboard?

    /// Membership in zero or more pinboards, stored as the pinboards'
    /// `objectID` URIs joined with `,` and bounded by a leading/trailing `,`
    /// (so `CONTAINS ",<id>,"` never matches on a partial id). A plain
    /// string rather than a true Core Data many-to-many relationship: the
    /// old `pinboard` to-one relationship above is left untouched to avoid
    /// a relationship-cardinality migration (to-one → to-many isn't a safe
    /// lightweight migration and `StorageService` nukes the store on a
    /// failed migration).
    @NSManaged var pinboardIDs: String?

    /// User-set label shown instead of the generic type name in the header.
    @NSManaged var customTitle: String?

    // Link preview (WhatsApp-style), fetched asynchronously after a .url
    // capture. `linkFetchedAt` is set on both success and failure so the
    // same URL isn't refetched every time it's re-copied.
    @NSManaged var linkTitle: String?
    @NSManaged var linkDescription: String?
    @NSManaged var linkImageData: Data?
    @NSManaged var linkFetchedAt: Date?

    var type: ClipItemType {
        ClipItemType(rawValue: typeRaw) ?? .text
    }

    private static let pinboardIDDelimiter = ","

    /// URI strings of every pinboard this item currently belongs to.
    var pinnedBoardURIs: [String] {
        guard let pinboardIDs, !pinboardIDs.isEmpty else { return [] }
        return pinboardIDs
            .trimmingCharacters(in: CharacterSet(charactersIn: Self.pinboardIDDelimiter))
            .components(separatedBy: Self.pinboardIDDelimiter)
            .filter { !$0.isEmpty }
    }

    var isPinned: Bool { !pinnedBoardURIs.isEmpty }

    func isPinned(to board: Pinboard) -> Bool {
        pinnedBoardURIs.contains(board.objectID.uriRepresentation().absoluteString)
    }

    /// Adds this item to `board` (no-op if already a member).
    func addPinboard(_ board: Pinboard) {
        let id = board.objectID.uriRepresentation().absoluteString
        var ids = pinnedBoardURIs
        guard !ids.contains(id) else { return }
        ids.append(id)
        pinboardIDs = Self.pinboardIDDelimiter + ids.joined(separator: Self.pinboardIDDelimiter) + Self.pinboardIDDelimiter
    }

    /// Removes this item from `board` (no-op if not a member).
    func removePinboard(_ board: Pinboard) {
        removePinboard(uri: board.objectID.uriRepresentation().absoluteString)
    }

    func removePinboard(uri: String) {
        let ids = pinnedBoardURIs.filter { $0 != uri }
        pinboardIDs = ids.isEmpty ? nil : Self.pinboardIDDelimiter + ids.joined(separator: Self.pinboardIDDelimiter) + Self.pinboardIDDelimiter
    }

    /// Toggles membership in `board`.
    func togglePinboard(_ board: Pinboard) {
        if isPinned(to: board) {
            removePinboard(board)
        } else {
            addPinboard(board)
        }
    }

    /// When the copied text is a bare hex color code ("#RGB", "#RRGGBB" or
    /// "RRGGBB"), the normalized "#RRGGBB" form; nil otherwise. Cards use
    /// this to render a live color swatch instead of plain text.
    var normalizedHex: String? {
        guard type == .text, let text = textContent?.trimmingCharacters(in: .whitespacesAndNewlines)
        else { return nil }
        let body = text.hasPrefix("#") ? String(text.dropFirst()) : text
        guard body.count == 3 || body.count == 6,
              body.allSatisfy(\.isHexDigit)
        else { return nil }
        let expanded = body.count == 3 ? body.map { "\($0)\($0)" }.joined() : body
        return "#\(expanded.uppercased())"
    }

    /// Short single-line preview used in lists.
    var previewLine: String {
        if let customTitle, !customTitle.isEmpty { return customTitle }
        switch type {
        case .image:
            return "Imagen"
        case .text, .url, .file:
            let text = linkTitle ?? textContent ?? ""
            let line = text
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .components(separatedBy: .newlines)
                .first ?? ""
            return line.isEmpty ? "(vacío)" : String(line.prefix(120))
        }
    }
}
