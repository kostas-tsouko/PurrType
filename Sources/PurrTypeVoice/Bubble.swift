import AppKit

// The whole surface handles clicks, including text and padding. No nested gesture competition.
final class Bubble: NSView {
    override var isFlipped: Bool { true }
    private let cat = IslandView(frame:NSMakeRect(0,0,250,50))
    private let words: NSAttributedString
    private let hint: String
    private let copyAction: () -> Void
    private let closeAction: () -> Void
    private let extent: CGFloat
    private var offset: CGFloat = 0
    private var hovering = false
    private var closeHover = false
    private var pressedClose = false
    private var closeBox: NSRect { NSMakeRect(bounds.width-42,6,36,36) }
    private var viewport: NSRect { NSMakeRect(20,49,bounds.width-40,bounds.height-67) }

    init(text:String, hint:String, copy:@escaping () -> Void, close:@escaping () -> Void) {
        self.hint = hint
        copyAction = copy
        closeAction = close
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3
        style.lineBreakMode = .byWordWrapping
        let line = NSAttributedString(string:text,attributes:[.font:NSFont.systemFont(ofSize:16,weight:.medium),
            .foregroundColor:NSColor.white,.paragraphStyle:style])
        words = line
        let h = ceil(line.boundingRect(with:NSSize(width:372,height:CGFloat.greatestFiniteMagnitude),
            options:[.usesLineFragmentOrigin,.usesFontLeading]).height)+4
        extent = h
        super.init(frame:NSMakeRect(0,0,412,67+min(196,max(25,h))))
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Copy transcript. " + text)
        setAccessibilityHelp("Press Escape to dismiss.")
        addTrackingArea(NSTrackingArea(rect:.zero,options:[.activeAlways,.inVisibleRect,.mouseEnteredAndExited,.mouseMoved],owner:self,userInfo:nil))
    }
    required init?(coder:NSCoder) { return nil }
    override func accessibilityPerformPress() -> Bool { copyAction(); return true }
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds,cursor:.pointingHand) }
    private func local(_ e:NSEvent) -> NSPoint { convert(e.locationInWindow,from:nil) }
    override func mouseEntered(with event:NSEvent) { mouseMoved(with:event) }
    override func mouseMoved(with event:NSEvent) {
        hovering = true
        closeHover = closeBox.contains(local(event))
        needsDisplay = true
    }
    override func mouseExited(with event:NSEvent) { hovering = false; closeHover = false; needsDisplay = true }
    override func mouseDown(with event:NSEvent) { pressedClose = closeBox.contains(local(event)) }
    override func mouseUp(with event:NSEvent) {
        guard bounds.contains(local(event)) else { return }
        if closeBox.contains(local(event)) { if pressedClose { closeAction() } }
        else if !pressedClose { copyAction() }
    }
    override func scrollWheel(with event:NSEvent) {
        offset = min(max(0,extent-viewport.height),max(0,offset-event.scrollingDeltaY*(event.hasPreciseScrollingDeltas ? 1 : 14)))
        needsDisplay = true
    }
    override func draw(_ dirtyRect:NSRect) {
        let lavender = NSColor(srgbRed:0.81,green:0.69,blue:1,alpha:1)
        let shape = NSBezierPath(roundedRect:bounds.insetBy(dx:1,dy:1),xRadius:23,yRadius:23)
        NSGradient(starting:NSColor(srgbRed:0.16,green:0.12,blue:0.23,alpha:1),
                   ending:NSColor(srgbRed:0.06,green:0.05,blue:0.085,alpha:1))?.draw(in:shape,angle:55)
        lavender.withAlphaComponent(hovering ? 0.8 : 0.38).setStroke()
        shape.stroke()
        cat.cat(0,happy:false)
        let label = hint.isEmpty ? "Click to copy" : hint + "   ·   Click to copy"
        (label as NSString).draw(at:NSPoint(x:58,y:17),withAttributes:[.font:NSFont.systemFont(ofSize:12,weight:.semibold),.foregroundColor:lavender])
        NSColor.white.withAlphaComponent(closeHover ? 0.26 : 0.11).setFill()
        NSBezierPath(ovalIn:closeBox.insetBy(dx:7,dy:7)).fill()
        let x = NSBezierPath()
        x.lineCapStyle = .round
        x.lineWidth = 1.5
        for sign in [CGFloat(-1),CGFloat(1)] {
            x.move(to:NSPoint(x:closeBox.midX-3.5,y:closeBox.midY-3.5*sign))
            x.line(to:NSPoint(x:closeBox.midX+3.5,y:closeBox.midY+3.5*sign))
        }
        NSColor.white.setStroke()
        x.stroke()
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect:viewport).addClip()
        words.draw(with:NSMakeRect(20,49-offset,372,extent),options:[.usesLineFragmentOrigin,.usesFontLeading])
        NSGraphicsContext.restoreGraphicsState()
        if extent > viewport.height {
            let ratio = viewport.height/extent
            lavender.setFill()
            NSBezierPath(roundedRect:NSMakeRect(400,49+ratio*offset,3,ratio*viewport.height),xRadius:1.5,yRadius:1.5).fill()
        }
    }
}
