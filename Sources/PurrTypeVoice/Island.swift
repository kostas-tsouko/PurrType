import AppKit


final class IslandView: NSView {
    var start = ProcessInfo.processInfo.systemUptime
    var entrance: Double? = -Double.infinity
    var thinking = false
    var happy = false
    var message = ""
    var reduced = false
    var levels = [Double](repeating: 0, count: 23)
    override var isFlipped: Bool { true }
    let violet = NSColor(srgbRed: 0.74, green: 0.52, blue: 1, alpha: 1)
    let rose = NSColor(srgbRed: 1, green: 0.62, blue: 0.85, alpha: 1)

    private static let catGrid = [
        "..v.........v..",
        "..vv.......vv..",
        "..vpv.....vpv..",
        "..vppvvvvvppv..",
        ".vvvvvvvvvvvvv.",
        ".vvvvvvvvvvvvv.",
        ".vvkkvvvvvkkvv.",
        "vvvwkvvvvvwkvvv",
        "vvvkkvvvvvkkvvv",
        "wwpvvvvkvvvvpww",
        ".vvvvvkpkvvvvv.",
        "wwvvvvvkvvvvvww",
        "..vvvvvvvvvvv..",
        "....vvvvvvv...."
    ]

    // Use the popup's pixel grid as a menu bar template so macOS can tint it
    // for the active menu bar appearance. The eye and nose pixels are cutouts.
    static func menuBarIcon(recording: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 20, height: 18), flipped: true) { _ in
            NSColor.black.setFill()
            for (row, line) in catGrid.enumerated() {
                for (col, pixel) in line.enumerated() where pixel != "." && pixel != "k" {
                    NSRect(x: CGFloat(col) + 2, y: CGFloat(row) + 2, width: 1, height: 1).fill()
                }
            }
            if recording {
                NSBezierPath(ovalIn: NSRect(x: 16, y: 0.5, width: 4, height: 4)).fill()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = recording ? "PurrType recording" : "PurrType"
        return image
    }

    // Pixel-cat logo for SwiftUI surfaces (Settings header, onboarding).
    // Same grid as the menu bar icon, rendered larger as a template image
    // so SwiftUI tints it with the theme accent color; eyes/nose stay
    // transparent cutouts, exactly like the menu bar appearance.
    static func logoImage(pixel: CGFloat = 3) -> NSImage {
        let image = NSImage(size: NSSize(width: 16 * pixel + 4, height: 14 * pixel + 4), flipped: true) { _ in
            NSColor.black.setFill()
            for (row, line) in catGrid.enumerated() {
                for (col, ch) in line.enumerated() where ch != "." && ch != "k" {
                    NSRect(x: CGFloat(col) * pixel + 2, y: CGFloat(row) * pixel + 2,
                           width: pixel, height: pixel).fill()
                }
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "PurrType"
        return image
    }

    func cat(_ time: Double, happy: Bool, origin: NSPoint = NSPoint(x:18,y:11), size:CGFloat = 2, opacity:CGFloat = 1) {
        let colors: [Character:NSColor] = ["v": violet,"p":rose,"w":.white,"k":.black]
        // Keep the full ear silhouette anchored to the head during each blink.
        let blink = time.truncatingRemainder(dividingBy: 3.4) > 3.28
        for (row,line) in Self.catGrid.enumerated() {
            for (col,pixel) in line.enumerated() {
                guard var color = colors[pixel] else { continue }
                if (6...8).contains(row) && (blink || happy) {
                    let eyeCenter = col == 3 || col == 11
                    let eyeEdge = col == 2 || col == 4 || col == 10 || col == 12
                    let smile = (eyeCenter && row == 6) || (eyeEdge && row == 7)
                    let close = row == 7 && (eyeCenter || col == 4 || col == 10)
                    color = (happy ? smile : close) ? .black : violet
                }
                color.withAlphaComponent(opacity).setFill()
                NSRect(x:origin.x+CGFloat(col)*size,y:origin.y+CGFloat(row)*size,width:size,height:size).fill()
            }
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSGraphicsContext.current?.cgContext.clear(bounds)
        let now = ProcessInfo.processInfo.systemUptime
        let time = now - start
        let cycle = reduced ? 0 : time
        // Focus lookup can block the main thread before AppKit draws the first frame.
        let firstFrame = entrance ?? now
        entrance = firstFrame
        let motion = IslandMotion.sample(elapsed:now-firstFrame,reduced:reduced)
        let width = CGFloat(motion.width), height = CGFloat(motion.height)
        let frame = NSRect(x:bounds.midX-width/2,y:bounds.midY-height/2,width:width,height:height)
        let outline = NSBezierPath(roundedRect:frame,xRadius:height/2,yRadius:height/2)
        NSGradient(starting:NSColor(calibratedWhite:0.075,alpha:0.99),
                   ending:NSColor(calibratedWhite:0.025,alpha:0.99))?.draw(in:outline,angle:90)
        NSGraphicsContext.saveGraphicsState()
        outline.addClip()
        let pixel = CGFloat(2*motion.catScale)
        let center = CGFloat(motion.catCenter)
        let catAlpha = CGFloat(max(0,min(1,(motion.height-20)/22)))
        cat(cycle,happy:happy,origin:NSPoint(x:center-7.5*pixel,y:bounds.midY-7*pixel),size:pixel,opacity:catAlpha)
        let alpha = CGFloat(motion.content)
        guard alpha > 0 else { NSGraphicsContext.restoreGraphicsState(); return }
        let font = NSFont.monospacedDigitSystemFont(ofSize: 15, weight: .medium)
        let attr: [NSAttributedString.Key:Any] = [.font: font, .foregroundColor: NSColor.white.withAlphaComponent(alpha)]
        if !message.isEmpty {
            (message as NSString).draw(at: NSPoint(x: 62, y: 15), withAttributes: attr)
        } else if thinking {
            for i in 0..<3 {
                violet.withAlphaComponent(alpha).setFill()
                let y = 22.0 + 3.0*sin(10*cycle - Double(i))
                NSBezierPath(ovalIn: NSRect(x: CGFloat(108+i*16), y:y, width:7, height:7)).fill()
            }
        } else {
            for i in 0..<23 {
                let x = Double(i)
                let level = levels[i]
                let h = (4 + 25 * level) * Double(alpha)
                let clearance = min(1,max(0,(64+x*5-Double(center)-16)/10))
                (i % 3 == 0 ? rose : violet).withAlphaComponent(alpha*CGFloat(clearance)).setFill()
                NSBezierPath(roundedRect: NSRect(x: 64+x*5, y: 25-h/2, width: 3, height: h), xRadius: 1.5, yRadius: 1.5).fill()
            }
            (String(format: "%d:%02d", max(0,Int(time))/60, max(0,Int(time))%60) as NSString).draw(at: NSPoint(x: 196, y: 15), withAttributes: attr)
        }
        NSGraphicsContext.restoreGraphicsState()
        NSColor.white.withAlphaComponent(0.06).setStroke()
        outline.lineWidth = 0.75
        outline.stroke()
    }
}

