import Foundation
import CoreData

/// Central persistent store in ~/Documents/Nexus/data/. Everything runs on
/// the main actor: the app is a lightweight menu bar utility and every
/// consumer (monitor timer, panels) already lives on the main thread.
@MainActor
final class StorageService {
    static let shared = StorageService()

    private let container: NSPersistentContainer
    var context: NSManagedObjectContext { container.viewContext }
    private(set) var isStoreAvailable = false
    private(set) var storeLoadError: Error?

    private init() {
        try? FileManager.default.createDirectory(
            at: Constants.dataDirectory, withIntermediateDirectories: true)
        let storeURL = Constants.dataDirectory.appendingPathComponent("Nexus.sqlite")

        container = NSPersistentContainer(
            name: "Nexus", managedObjectModel: Self.managedObjectModel)
        let description = NSPersistentStoreDescription(url: storeURL)
        description.shouldMigrateStoreAutomatically = true
        description.shouldInferMappingModelAutomatically = true
        container.persistentStoreDescriptions = [description]
        container.loadPersistentStores { _, error in
            if let error {
                // Never delete a user's clipboard history because Core Data
                // cannot open it. Keep the store intact for backup/recovery.
                self.storeLoadError = error
                NSLog("Nexus could not open persistent store at %@: %@", storeURL.path, error.localizedDescription)
            } else {
                self.isStoreAvailable = true
                self.migrateLegacySinglePinboard()
            }
        }
        context.automaticallyMergesChangesFromParent = true
    }

    /// One-time upgrade for items pinned before multi-pinboard support: the
    /// old to-one `pinboard` relationship still holds their board, but
    /// queries now read the new `pinboardIDs` string — copy it over once.
    private func migrateLegacySinglePinboard() {
        let request = NSFetchRequest<ClipItem>(entityName: "ClipItem")
        request.predicate = NSPredicate(format: "pinboard != nil AND pinboardIDs == nil")
        for item in (try? context.fetch(request)) ?? [] {
            if let board = item.pinboard {
                item.addPinboard(board)
            }
        }
        save()
    }

    // MARK: - Model

    private static let managedObjectModel: NSManagedObjectModel = {
        func attribute(_ name: String, _ type: NSAttributeDescription.AttributeType,
                       optional: Bool = false, external: Bool = false,
                       defaultValue: Any? = nil) -> NSAttributeDescription {
            let attr = NSAttributeDescription()
            attr.name = name
            attr.type = type
            attr.isOptional = optional
            attr.allowsExternalBinaryDataStorage = external
            attr.defaultValue = defaultValue
            return attr
        }

        let clip = NSEntityDescription()
        clip.name = "ClipItem"
        clip.managedObjectClassName = NSStringFromClass(ClipItem.self)

        let board = NSEntityDescription()
        board.name = "Pinboard"
        board.managedObjectClassName = NSStringFromClass(Pinboard.self)

        let clipToBoard = NSRelationshipDescription()
        clipToBoard.name = "pinboard"
        clipToBoard.destinationEntity = board
        clipToBoard.maxCount = 1
        clipToBoard.isOptional = true
        clipToBoard.deleteRule = .nullifyDeleteRule

        let boardToClips = NSRelationshipDescription()
        boardToClips.name = "items"
        boardToClips.destinationEntity = clip
        boardToClips.maxCount = 0 // to-many
        boardToClips.isOptional = true
        boardToClips.deleteRule = .nullifyDeleteRule

        clipToBoard.inverseRelationship = boardToClips
        boardToClips.inverseRelationship = clipToBoard

        clip.properties = [
            attribute("contentHash", .string),
            attribute("createdAt", .date),
            attribute("typeRaw", .string),
            attribute("textContent", .string, optional: true),
            attribute("imageData", .binaryData, optional: true, external: true),
            attribute("sourceAppName", .string, optional: true),
            attribute("sourceAppBundleID", .string, optional: true),
            attribute("customTitle", .string, optional: true),
            attribute("linkTitle", .string, optional: true),
            attribute("linkDescription", .string, optional: true),
            attribute("linkImageData", .binaryData, optional: true, external: true),
            attribute("linkFetchedAt", .date, optional: true),
            attribute("pinboardIDs", .string, optional: true),
            clipToBoard
        ]
        board.properties = [
            attribute("name", .string),
            attribute("colorHex", .string),
            attribute("createdAt", .date),
            attribute("emoji", .string, optional: true),
            attribute("sortOrder", .integer32, optional: true, defaultValue: 0),
            boardToClips
        ]

        let model = NSManagedObjectModel()
        model.entities = [clip, board]
        return model
    }()

    // MARK: - Capture

    /// Inserts a new item, or bumps the existing one to the top when the
    /// same content was already captured (deduplication). Returns the item
    /// so callers can act on genuinely new captures (e.g. fetch a link
    /// preview for a freshly-copied URL).
    @discardableResult
    func capture(hash: String,
                 type: ClipItemType,
                 text: String?,
                 imageData: Data?,
                 sourceAppName: String?,
                 sourceAppBundleID: String?) -> ClipItem {
        let item: ClipItem
        if let existing = self.item(withHash: hash) {
            item = existing
            item.createdAt = .now
            item.sourceAppName = sourceAppName
            item.sourceAppBundleID = sourceAppBundleID
        } else {
            item = NSEntityDescription.insertNewObject(
                forEntityName: "ClipItem", into: context) as! ClipItem
            item.contentHash = hash
            item.typeRaw = type.rawValue
            item.textContent = text
            item.imageData = imageData
            item.sourceAppName = sourceAppName
            item.sourceAppBundleID = sourceAppBundleID
            item.createdAt = .now
        }
        save()
        return item
    }

    /// Updates an item's text after the user manually edits it, rehashing
    /// so dedup still matches future copies of the new content.
    func updateText(_ item: ClipItem, newText: String) {
        item.textContent = newText
        item.contentHash = ContentHasher.sha256(of: newText)
        save()
    }

    func item(withHash hash: String) -> ClipItem? {
        let request = NSFetchRequest<ClipItem>(entityName: "ClipItem")
        request.predicate = NSPredicate(format: "contentHash == %@", hash)
        request.fetchLimit = 1
        return (try? context.fetch(request))?.first
    }

    // MARK: - Queries

    /// Paginated, newest-first fetch used by the main panel (infinite scroll).
    func items(search: String, pinboard: Pinboard?, offset: Int, limit: Int) -> [ClipItem] {
        let request = NSFetchRequest<ClipItem>(entityName: "ClipItem")
        request.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: false)]
        var predicates: [NSPredicate] = []
        if let pinboard {
            predicates.append(NSPredicate(format: "pinboardIDs CONTAINS %@", boundID(for: pinboard)))
        }
        if !search.isEmpty {
            predicates.append(NSPredicate(
                format: "textContent CONTAINS[cd] %@ OR customTitle CONTAINS[cd] %@ OR linkTitle CONTAINS[cd] %@",
                search, search, search))
        }
        if !predicates.isEmpty {
            request.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
        }
        request.fetchOffset = offset
        request.fetchLimit = limit
        return (try? context.fetch(request)) ?? []
    }

    func recentItems(limit: Int) -> [ClipItem] {
        let request = NSFetchRequest<ClipItem>(entityName: "ClipItem")
        request.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: false)]
        request.fetchLimit = limit
        return (try? context.fetch(request)) ?? []
    }

    /// A pinboard's `objectID` URI bounded by the `,` delimiter used in
    /// `ClipItem.pinboardIDs`, so `CONTAINS` matches only the full id.
    private func boundID(for board: Pinboard) -> String {
        ",\(board.objectID.uriRepresentation().absoluteString),"
    }

    func pinboards() -> [Pinboard] {
        let request = NSFetchRequest<Pinboard>(entityName: "Pinboard")
        request.sortDescriptors = [
            NSSortDescriptor(key: "sortOrder", ascending: true),
            NSSortDescriptor(key: "createdAt", ascending: true)
        ]
        return (try? context.fetch(request)) ?? []
    }

    // MARK: - Mutations

    func createPinboard(name: String, colorHex: String, emoji: String? = nil) -> Pinboard {
        let board = NSEntityDescription.insertNewObject(
            forEntityName: "Pinboard", into: context) as! Pinboard
        board.name = name
        board.colorHex = colorHex
        board.emoji = emoji
        board.createdAt = .now
        board.sortOrder = Int32(pinboards().count)
        save()
        return board
    }

    /// Persists a new manual order after the user drags pinboards around.
    func reorderPinboards(_ boards: [Pinboard]) {
        for (index, board) in boards.enumerated() {
            board.sortOrder = Int32(index)
        }
        save()
    }

    func deletePinboard(_ board: Pinboard) {
        let uri = board.objectID.uriRepresentation().absoluteString
        let request = NSFetchRequest<ClipItem>(entityName: "ClipItem")
        request.predicate = NSPredicate(format: "pinboardIDs CONTAINS %@", boundID(for: board))
        for item in (try? context.fetch(request)) ?? [] {
            item.removePinboard(uri: uri)
        }
        context.delete(board)
        save()
    }

    func delete(_ item: ClipItem) {
        context.delete(item)
        save()
    }

    /// Removes the whole history. Pinned items survive unless
    /// `includePinned` is set.
    func clearHistory(includePinned: Bool) {
        let request = NSFetchRequest<ClipItem>(entityName: "ClipItem")
        if !includePinned {
            request.predicate = NSPredicate(format: "pinboardIDs == nil OR pinboardIDs == %@", "")
        }
        for item in (try? context.fetch(request)) ?? [] {
            context.delete(item)
        }
        save()
        NotificationCenter.default.post(name: .nexusHistoryCleared, object: nil)
    }

    /// 30-day retention, run at launch. Pinboard items are permanent.
    func cleanupExpired() {
        repairMissingDates()
        let cutoff = Calendar.current.date(
            byAdding: .day, value: -Constants.retentionDays, to: .now) ?? .now
        let request = NSFetchRequest<ClipItem>(entityName: "ClipItem")
        request.predicate = NSPredicate(
            format: "createdAt < %@ AND (pinboardIDs == nil OR pinboardIDs == %@)",
            cutoff as NSDate, "")
        for item in (try? context.fetch(request)) ?? [] {
            context.delete(item)
        }
        save()
    }

    /// `createdAt` is declared non-optional in Swift, but a handful of rows
    /// (from an earlier build, or a save interrupted mid-write) can end up
    /// with a SQL NULL in that column. Reading it through the plain `Date`
    /// property then crashes while bridging nil to a non-optional type —
    /// this patches any such rows via KVC (which doesn't go through that
    /// crashing accessor) before anything else touches them.
    private func repairMissingDates() {
        for entityName in ["ClipItem", "Pinboard"] {
            let request = NSFetchRequest<NSManagedObject>(entityName: entityName)
            request.predicate = NSPredicate(format: "createdAt == nil")
            for object in (try? context.fetch(request)) ?? [] {
                object.setValue(Date(), forKey: "createdAt")
            }
        }
        save()
    }

    func save() {
        guard isStoreAvailable, context.hasChanges else { return }
        do {
            try context.save()
        } catch {
            NSLog("Nexus could not save persistent store: %@", error.localizedDescription)
        }
    }
}
