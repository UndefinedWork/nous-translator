import SwiftUI
import AppKit

/// Shared feedback for custom controls. Hover never changes the layout or activates an action.
struct HoverButtonStyle: ButtonStyle {
    var standard = false
    var hoverScale: CGFloat = 1.035
    func makeBody(configuration: Configuration) -> some View {
        HoverButtonLabel(configuration: configuration, standard: standard, hoverScale: hoverScale)
    }
}
private struct HoverButtonLabel: View {
    let configuration: ButtonStyleConfiguration
    let standard: Bool
    let hoverScale: CGFloat
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        configuration.label
            .padding(.horizontal, standard ? 10 : 0).padding(.vertical, standard ? 5 : 0)
            .foregroundColor(configuration.role == .destructive ? .red : nil)
            .background(Color.primary.opacity(enabled && configuration.isPressed ? 0.14 : enabled && hovering ? 0.09 : standard ? 0.055 : 0), in: RoundedRectangle(cornerRadius: standard ? 8 : 18))
            .brightness(enabled && hovering ? 0.035 : 0)
            .scaleEffect(reduceMotion || !enabled ? 1 : configuration.isPressed ? 0.96 : hovering ? hoverScale : 1)
            .opacity(enabled ? 1 : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: standard ? 8 : 18))
            .onHover { hovering = $0 && enabled }
            .onChange(of: enabled) { _, value in if !value { hovering = false } }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hovering)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

/// Tracks pointer entry and exit across the view's entire visible rect using AppKit
/// `NSTrackingArea` (active even in non-activating floating panels) without intercepting
/// clicks, drags, context menus, or text selection.
struct HoverAreaTracker: NSViewRepresentable {
    var onChange: @MainActor (Bool) -> Void

    func makeNSView(context: Context) -> HoverTrackingView {
        let view = HoverTrackingView()
        view.onChange = onChange
        return view
    }

    func updateNSView(_ nsView: HoverTrackingView, context: Context) {
        nsView.onChange = onChange
    }
}

final class HoverTrackingView: NSView {
    var onChange: @MainActor (Bool) -> Void = { _ in }
    private var activeTrackingArea: NSTrackingArea?
    private var isInside = false

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let activeTrackingArea { removeTrackingArea(activeTrackingArea) }
        let currentlyInside = pointerInsideVisibleRect()
        var options: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeAlways, .inVisibleRect]
        if currentlyInside { options.insert(.assumeInside) }
        let area = NSTrackingArea(rect: .zero, options: options, owner: self, userInfo: nil)
        addTrackingArea(area)
        activeTrackingArea = area
        report(currentlyInside, async: true)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        report(pointerInsideVisibleRect(), async: true)
    }

    override func mouseEntered(with event: NSEvent) {
        report(true, async: false)
    }

    override func mouseExited(with event: NSEvent) {
        report(false, async: false)
    }

    private func pointerInsideVisibleRect() -> Bool {
        guard let window, window.isVisible, !visibleRect.isEmpty else { return false }
        guard NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0) == window.windowNumber else {
            return false
        }
        let point = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        return visibleRect.contains(point)
    }

    private func report(_ inside: Bool, async: Bool) {
        guard inside != isInside else { return }
        isInside = inside
        let callback = onChange
        if async {
            DispatchQueue.main.async { callback(inside) }
        } else {
            callback(inside)
        }
    }
}
