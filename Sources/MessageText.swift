import SwiftUI
import AppKit

/// Bound each selectable text layout, without truncating the stored or displayed message.
enum MessageTextLayout {
    static let blockLimit = 2048
    static func blocks(_ text: String) -> [String] {
        var result: [String] = []
        var start = text.startIndex
        while start < text.endIndex {
            var end = text.index(start, offsetBy: blockLimit, limitedBy: text.endIndex) ?? text.endIndex
            if end != text.endIndex,
               let newline = text[start..<end].lastIndex(of: "\n"),
               text.distance(from: start, to: newline) > blockLimit / 2 {
                end = text.index(after: newline)
            }
            result.append(String(text[start..<end]))
            start = end
        }
        return result
    }
}

@MainActor enum MessageTextCache {
    final class Entry: NSObject {
        let blocks: [AttributedString]
        init(_ blocks: [AttributedString]) { self.blocks = blocks }
    }
    static let cache: NSCache<NSString, Entry> = {
        let cache = NSCache<NSString, Entry>()
        cache.totalCostLimit = 4_000_000
        cache.countLimit = 128
        return cache
    }()
    static func blocks(_ text: String, markdown: Bool, useCache: Bool = true, compactParagraphBreaks: Bool = false) -> [AttributedString] {
        if useCache {
            let key = ((markdown ? "md:" : "plain:") + (compactParagraphBreaks ? "p1:" : "p0:") + text) as NSString
            if let entry = cache.object(forKey: key) { return entry.blocks }
            let blocks = renderBlocks(text, markdown: markdown, compactParagraphBreaks: compactParagraphBreaks)
            cache.setObject(Entry(blocks), forKey: key, cost: text.utf16.count * 4)
            return blocks
        }
        // Streaming responses update every 50ms; bypass NSCache to avoid evicting completed messages.
        return renderBlocks(text, markdown: markdown, compactParagraphBreaks: compactParagraphBreaks)
    }
    private static func renderBlocks(_ text: String, markdown: Bool, compactParagraphBreaks: Bool) -> [AttributedString] {
        MessageTextLayout.blocks(text).map { block in
            var rendered = markdown
                ? ((try? AttributedString(markdown: block, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(block))
                : AttributedString(block)
            if compactParagraphBreaks {
                // Tighten only the blank separator line (the second newline) so paragraph gaps feel crisp
                // while keeping the entire message in one Text view for cross-paragraph selection.
                var searchStart = rendered.startIndex
                while let range = rendered[searchStart...].range(of: "\n\n") {
                    let secondNewline = rendered.index(afterCharacter: range.lowerBound)
                    if secondNewline < range.upperBound {
                        rendered[secondNewline..<range.upperBound].font = .system(size: 8)
                    }
                    searchStart = range.upperBound
                }
            }
            return rendered
        }
    }
}

struct MessageText: View {
    let text: String
    var markdown = true
    var copyText: String? = nil
    var useCache = true
    var compactParagraphBreaks = false
    var body: some View {
        let blocks = MessageTextCache.blocks(text, markdown: markdown, useCache: useCache, compactParagraphBreaks: compactParagraphBreaks)
        Group {
            if blocks.count <= 1 {
                Text(blocks.first ?? AttributedString("")).textSelection(.enabled)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(blocks.indices, id: \.self) { index in
                        Text(blocks[index]).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .contextMenu {
            Button(L10n.text("Copy full message", zh: "复制完整内容")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(copyText ?? text, forType: .string)
            }
        }
    }
}
