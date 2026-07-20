import AppKit
import ApplicationServices

/// A click-through, floating window that mirrors each exposed AX text range.
@MainActor
final class HighlightOverlayController {
    private let panel: NSPanel
    private let canvas = HighlightCanvasView()
    private let tooltipPanel: NSPanel
    private let tooltipLabel = NSTextField(wrappingLabelWithString: "")
    private var regions: [HighlightedRegion] = []
    private var hoverTimer: Timer?
    private var visibleTooltipID: UUID?
    private(set) var lastDiagnostic = "Overlay has not received a detection yet."

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        // The dedicated assistive-technology level remains above document
        // windows without activating ToneGuard or stealing keyboard focus.
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.assistiveTechHighWindow)))
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        canvas.autoresizingMask = [.width, .height]
        panel.contentView = canvas

        tooltipPanel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        tooltipPanel.isOpaque = false
        tooltipPanel.backgroundColor = .clear
        tooltipPanel.hasShadow = true
        tooltipPanel.ignoresMouseEvents = true
        tooltipPanel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.assistiveTechHighWindow)))
        tooltipPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let tooltipBackground = NSVisualEffectView()
        tooltipBackground.material = .hudWindow
        tooltipBackground.blendingMode = .withinWindow
        tooltipBackground.state = .active
        tooltipBackground.wantsLayer = true
        tooltipBackground.layer?.cornerRadius = 8
        tooltipLabel.textColor = .labelColor
        tooltipLabel.font = .systemFont(ofSize: 12)
        tooltipLabel.maximumNumberOfLines = 4
        tooltipLabel.preferredMaxLayoutWidth = 300
        tooltipLabel.frame = NSRect(x: 10, y: 8, width: 300, height: 60)
        tooltipLabel.autoresizingMask = [.width, .height]
        tooltipBackground.addSubview(tooltipLabel)
        tooltipPanel.contentView = tooltipBackground
    }

    @discardableResult
    func show(matches: [ToxicityMatch], in editor: AXUIElement) -> Bool {
        guard !matches.isEmpty else { lastDiagnostic = "Overlay hidden: no matches."; hide(); return false }
        var position = CGPoint.zero
        var size = CGSize.zero
        guard let positionValue = attributeValue(kAXPositionAttribute as CFString, from: editor),
              let sizeValue = attributeValue(kAXSizeAttribute as CFString, from: editor),
              AXValueGetValue(positionValue, .cgPoint, &position),
              AXValueGetValue(sizeValue, .cgSize, &size),
              size.width > 0, size.height > 0 else { lastDiagnostic = "Overlay unavailable: focused editor has no usable AX frame."; hide(); return false }

        let desktopFrame = NSScreen.screens.map(\.frame).reduce(CGRect.null) { $0.union($1) }
        guard !desktopFrame.isNull else { lastDiagnostic = "Overlay unavailable: no desktop screen frame."; hide(); return false }
        let highlightedRegions = matches.compactMap { match -> HighlightedRegion? in
            var textRange = CFRange(location: match.range.location, length: match.range.length)
            guard let rangeValue = AXValueCreate(.cfRange, &textRange) else { return nil }
            var boundsValue: CFTypeRef?
            guard AXUIElementCopyParameterizedAttributeValue(editor, kAXBoundsForRangeParameterizedAttribute as CFString, rangeValue, &boundsValue) == .success,
                  let boundsValue else { return nil }
            let bounds = (boundsValue as! AXValue)
            var rect = CGRect.zero
            guard AXValueGetValue(bounds, .cgRect, &rect) else { return nil }
            // Draw in desktop-canvas coordinates instead of editor coordinates.
            // This avoids relying on a target app's window/content coordinate
            // conventions, which vary between AppKit, Electron, and browsers.
            let screenRect = appKitScreenRect(fromAccessibilityRect: rect)
            let canvasRect = CGRect(
                x: screenRect.minX - desktopFrame.minX,
                y: desktopFrame.maxY - screenRect.maxY,
                width: screenRect.width,
                height: screenRect.height
            )
            return HighlightedRegion(match: match, screenRect: screenRect, canvasRect: canvasRect)
        }

        guard !highlightedRegions.isEmpty else { lastDiagnostic = "Overlay unavailable: AXBoundsForRange did not return geometry."; hide(); return false }
        regions = highlightedRegions
        canvas.rects = highlightedRegions.map(\.canvasRect)
        panel.setFrame(desktopFrame, display: true)
        panel.orderFrontRegardless()
        startHoverTracking()
        lastDiagnostic = "Overlay ordered front: \(highlightedRegions.count) rect(s), desktop \(Int(desktopFrame.width))×\(Int(desktopFrame.height)), level \(panel.level.rawValue)."
        return true
    }

    func hide() {
        panel.orderOut(nil)
        tooltipPanel.orderOut(nil)
        hoverTimer?.invalidate()
        hoverTimer = nil
        regions = []
        visibleTooltipID = nil
    }

    func showPreview() {
        let desktopFrame = NSScreen.screens.map(\.frame).reduce(CGRect.null) { $0.union($1) }
        guard !desktopFrame.isNull else { return }
        // A large center marker that is independent of Accessibility geometry.
        canvas.rects = [CGRect(
            x: desktopFrame.width * 0.25,
            y: desktopFrame.height * 0.25,
            width: desktopFrame.width * 0.50,
            height: min(180, desktopFrame.height * 0.25)
        )]
        panel.setFrame(desktopFrame, display: true)
        panel.orderFrontRegardless()
        lastDiagnostic = "Overlay preview ordered front."
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.hide() }
    }

    private func attributeValue(_ attribute: CFString, from element: AXUIElement) -> AXValue? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success else { return nil }
        guard let value else { return nil }
        return (value as! AXValue)
    }

    private func appKitScreenRect(fromAccessibilityRect rect: CGRect) -> CGRect {
        // Accessibility uses a global top-left coordinate system. AppKit uses a
        // global bottom-left coordinate system; this also works for a desktop
        // with displays arranged vertically.
        let desktopTop = NSScreen.screens.map(\.frame.maxY).max() ?? NSScreen.main?.frame.maxY ?? 0
        return CGRect(x: rect.minX, y: desktopTop - rect.maxY, width: rect.width, height: rect.height)
    }

    private func startHoverTracking() {
        hoverTimer?.invalidate()
        hoverTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.updateTooltip(at: NSEvent.mouseLocation)
            }
        }
    }

    private func updateTooltip(at mouseLocation: CGPoint) {
        guard let region = regions.first(where: { $0.screenRect.insetBy(dx: -3, dy: -3).contains(mouseLocation) }) else {
            tooltipPanel.orderOut(nil)
            visibleTooltipID = nil
            return
        }
        guard visibleTooltipID != region.match.id else { return }
        visibleTooltipID = region.match.id
        let match = region.match
        tooltipLabel.stringValue = "\(match.phrase) · \(match.category.rawValue) · \(Int(match.confidence * 100))%\n\(match.reason)"
        tooltipLabel.sizeToFit()
        let width: CGFloat = 320
        let height = max(48, tooltipLabel.frame.height + 16)
        tooltipLabel.frame = NSRect(x: 10, y: 8, width: width - 20, height: height - 16)
        tooltipPanel.setContentSize(NSSize(width: width, height: height))
        tooltipPanel.setFrameOrigin(NSPoint(x: mouseLocation.x + 14, y: mouseLocation.y + 16))
        tooltipPanel.orderFrontRegardless()
    }
}

private struct HighlightedRegion {
    let match: ToxicityMatch
    let screenRect: CGRect
    let canvasRect: CGRect
}

private final class HighlightCanvasView: NSView {
    var rects: [CGRect] = [] { didSet { needsDisplay = true } }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.systemRed.withAlphaComponent(0.23).setFill()
        NSColor.systemRed.withAlphaComponent(0.92).setStroke()
        for rect in rects {
            let path = NSBezierPath(roundedRect: rect.insetBy(dx: -1, dy: -1), xRadius: 3, yRadius: 3)
            path.lineWidth = 1.5
            path.fill()
            path.stroke()
        }
    }
}
