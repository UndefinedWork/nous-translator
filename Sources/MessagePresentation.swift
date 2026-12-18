import SwiftUI
import AppKit
import ImageIO
struct SentMessageView: View {
    let message: ChatMessage
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(message.files, id: \.path) { file in
                Button { NSWorkspace.shared.open(URL(fileURLWithPath: file.path)) } label: {
                    VStack(alignment: .leading) {
                        if let image = AttachmentThumbnail.image(file.path) {
                            Image(nsImage: image).resizable().scaledToFit().frame(maxWidth: 210, maxHeight: 140).clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        Label(file.name, systemImage: "doc").font(.caption).lineLimit(1)
                    }
                }.buttonStyle(.plain)
            }
            if !message.text.isEmpty { Text(message.text).textSelection(.enabled) }
        }.font(.system(size: 14)).padding(12)
            .background(TelosTheme.bubble, in: RoundedRectangle(cornerRadius: 18))
            .overlay(alignment: .bottomTrailing) {
                Tail().fill(TelosTheme.bubble).frame(width: 10, height: 12).offset(x: 5, y: -1)
            }
    }
}
private struct Tail: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in p.move(to: .zero); p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.maxY), control: CGPoint(x: 0, y: r.maxY)); p.addQuadCurve(to: CGPoint(x: 0, y: r.maxY - 3), control: CGPoint(x: r.midX, y: r.maxY)); p.closeSubpath() }
    }
}
struct CopyableReply: View {
    let text: String
    var canCopy = true
    var markdown = true
    var useCache = true
    var compactParagraphBreaks = false
    var speakID: String? = nil
    var speakLanguage: TranslationLanguage? = nil
    var contentInsets = EdgeInsets()
    var onRetranslate: (() -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var speech = SpeechPlayer.shared
    @State private var hovered = false
    @State private var hideTask: Task<Void, Never>? = nil
    @State private var copied = false
    private let buttonSize: CGFloat = 28
    private var isSpeaking: Bool { speakID != nil && speech.activeID == speakID }
    private var actionsVisible: Bool { canCopy && (hovered || copied || isSpeaking) }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MessageText(text: text, markdown: markdown, useCache: useCache, compactParagraphBreaks: compactParagraphBreaks)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 4) {
                Button {
                    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
                    copied = true
                } label: {
                    CopyGlyph(copied: copied, size: buttonSize)
                }
                .buttonStyle(HoverButtonStyle(hoverScale: 1.0))
                .help(copied ? L10n.text("Copied", zh: "已复制") : L10n.text("Copy", zh: "复制"))
                .accessibilityLabel(L10n.text("Copy response", zh: "复制回复"))

                if let speakID {
                    Button {
                        speech.toggle(id: speakID, text: text, language: speakLanguage)
                    } label: {
                        Image(systemName: isSpeaking ? "stop.circle.fill" : "speaker.wave.2")
                            .font(.system(size: 13))
                            .foregroundStyle(isSpeaking ? .primary : .secondary)
                            .frame(width: buttonSize, height: buttonSize).contentShape(Rectangle())
                    }
                    .buttonStyle(HoverButtonStyle(hoverScale: 1.0))
                    .help(isSpeaking ? L10n.text("Stop speaking", zh: "停止朗读") : L10n.text("Speak", zh: "朗读"))
                    .accessibilityLabel(isSpeaking ? L10n.text("Stop speaking", zh: "停止朗读") : L10n.text("Speak text", zh: "朗读文本"))
                }

                if let onRetranslate {
                    Button(action: onRetranslate) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                            .frame(width: buttonSize, height: buttonSize).contentShape(Rectangle())
                    }
                    .buttonStyle(HoverButtonStyle(hoverScale: 1.0))
                    .help(L10n.text("Retranslate (⌘R)", zh: "重新翻译 (⌘R)"))
                    .accessibilityLabel(L10n.text("Retranslate", zh: "重新翻译"))
                }
            }
            .padding(.top, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .opacity(actionsVisible ? 1 : 0)
            .allowsHitTesting(actionsVisible)
            .accessibilityHidden(!canCopy)
            .animation(reduceMotion ? nil : .easeOut(duration: actionsVisible ? 0.12 : 0.16), value: actionsVisible)
        }
        .padding(contentInsets)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HoverAreaTracker { updateHover($0) })
        .onDisappear {
            hideTask?.cancel()
            hideTask = nil
            hovered = false
        }
        .task(id: copied) {
            guard copied else { return }
            do { try await Task.sleep(nanoseconds: 1_500_000_000); copied = false } catch {}
        }
    }

    private func updateHover(_ inside: Bool) {
        hideTask?.cancel()
        hideTask = nil
        if inside {
            if !hovered { hovered = true }
        } else {
            guard hovered else { return }
            hideTask = Task { @MainActor in
                do {
                    try await Task.sleep(nanoseconds: 220_000_000)
                    hovered = false
                } catch {}
            }
        }
    }
}
struct CopyGlyph: View {
    let copied: Bool
    var size: CGFloat = 24
    var body: some View {
        ZStack {
            Image(systemName: "square.on.square").opacity(copied ? 0 : 1)
            Image(systemName: "checkmark").opacity(copied ? 1 : 0)
        }.font(.system(size: 13)).foregroundStyle(.secondary)
            .frame(width: size, height: size).contentShape(Rectangle())
            .transaction { $0.animation = nil }
    }
}
struct MessageArrival: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    func body(content: Content) -> some View {
        content.opacity(appeared ? 1 : 0).offset(y: appeared || reduceMotion ? 0 : 6)
            .onAppear { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { appeared = true } }
    }
}

@MainActor private enum AttachmentThumbnail {
    static let cache = NSCache<NSString, NSImage>()
    static func image(_ path: String) -> NSImage? {
        if let cached = cache.object(forKey: path as NSString) { return cached }
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 420, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { return nil }
        let result = NSImage(cgImage: cg, size: .zero)
        cache.totalCostLimit = 16 * 1024 * 1024
        cache.setObject(result, forKey: path as NSString, cost: cg.bytesPerRow * cg.height)
        return result
    }
}
