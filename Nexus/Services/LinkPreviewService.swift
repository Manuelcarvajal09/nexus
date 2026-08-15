import AppKit
import Foundation

/// Fetches a WhatsApp-style preview (title, description, image) for a
/// copied URL. No external dependencies are allowed in this project, so
/// Open Graph tags are pulled out of the raw HTML with regular expressions
/// instead of a real HTML parser — good enough for the vast majority of
/// sites, which is all a clipboard preview needs.
enum LinkPreviewService {
    private static let maxImageDimension: CGFloat = 480

    /// Fetches the preview off the main actor, then writes the result back
    /// onto the item (which lives on the main-actor Core Data context) and
    /// refreshes the UI. `linkFetchedAt` is stamped even on failure so the
    /// same URL isn't retried every time it's re-copied.
    static func fetchAndStore(for item: ClipItem) {
        guard let urlString = item.textContent,
              let url = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https"
        else { return }

        Task {
            let preview = await fetch(url: url)
            await MainActor.run {
                item.linkTitle = preview?.title
                item.linkDescription = preview?.description
                item.linkImageData = preview?.imageData
                item.linkFetchedAt = .now
                StorageService.shared.save()
                NotificationCenter.default.post(name: .nexusClipboardChanged, object: nil)
            }
        }
    }

    struct Preview {
        var title: String?
        var description: String?
        var imageData: Data?
    }

    private static func fetch(url: URL) async -> Preview? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 6
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) NexusClipboard/1.0",
            forHTTPHeaderField: "User-Agent")

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
        else { return nil }

        let title = metaContent(html, property: "og:title") ?? htmlTitle(html)
        let description = metaContent(html, property: "og:description")
            ?? metaContent(html, name: "description")
        guard title != nil || description != nil || metaContent(html, property: "og:image") != nil
        else { return nil }

        var imageData: Data?
        if let imageURLString = metaContent(html, property: "og:image"),
           let imageURL = URL(string: imageURLString, relativeTo: url)?.absoluteURL {
            imageData = await downloadThumbnail(from: imageURL)
        }

        return Preview(title: title, description: description, imageData: imageData)
    }

    /// Downloads the preview image and shrinks it so a random website's
    /// hero image doesn't balloon Nexus's local database.
    private static func downloadThumbnail(from url: URL) async -> Data? {
        guard let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true,
              let image = NSImage(data: data)
        else { return nil }

        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(1, maxImageDimension / max(size.width, size.height))
        let targetSize = NSSize(width: size.width * scale, height: size.height * scale)

        let resized = NSImage(size: targetSize)
        resized.lockFocus()
        image.draw(in: NSRect(origin: .zero, size: targetSize),
                   from: NSRect(origin: .zero, size: size),
                   operation: .copy, fraction: 1)
        resized.unlockFocus()

        guard let tiff = resized.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff)
        else { return data }
        return rep.representation(using: .png, properties: [:]) ?? data
    }

    // MARK: - Minimal HTML meta-tag extraction

    private static func metaContent(_ html: String, property: String) -> String? {
        firstMatch(html, patterns: [
            "<meta[^>]+property=[\"']\(NSRegularExpression.escapedPattern(for: property))[\"'][^>]+content=[\"']([^\"']*)[\"']",
            "<meta[^>]+content=[\"']([^\"']*)[\"'][^>]+property=[\"']\(NSRegularExpression.escapedPattern(for: property))[\"']"
        ])
    }

    private static func metaContent(_ html: String, name: String) -> String? {
        firstMatch(html, patterns: [
            "<meta[^>]+name=[\"']\(NSRegularExpression.escapedPattern(for: name))[\"'][^>]+content=[\"']([^\"']*)[\"']",
            "<meta[^>]+content=[\"']([^\"']*)[\"'][^>]+name=[\"']\(NSRegularExpression.escapedPattern(for: name))[\"']"
        ])
    }

    private static func htmlTitle(_ html: String) -> String? {
        firstMatch(html, patterns: ["<title[^>]*>([^<]*)</title>"])
    }

    private static func firstMatch(_ html: String, patterns: [String]) -> String? {
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(
                pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators])
            else { continue }
            let range = NSRange(html.startIndex..., in: html)
            if let match = regex.firstMatch(in: html, options: [], range: range),
               match.numberOfRanges > 1,
               let matchRange = Range(match.range(at: 1), in: html) {
                let decoded = decodeHTMLEntities(String(html[matchRange]))
                if !decoded.isEmpty { return decoded }
            }
        }
        return nil
    }

    private static func decodeHTMLEntities(_ string: String) -> String {
        let entities: [String: String] = [
            "&amp;": "&", "&quot;": "\"", "&#39;": "'", "&apos;": "'",
            "&lt;": "<", "&gt;": ">", "&nbsp;": " "
        ]
        var result = string
        for (entity, replacement) in entities {
            result = result.replacingOccurrences(of: entity, with: replacement)
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
