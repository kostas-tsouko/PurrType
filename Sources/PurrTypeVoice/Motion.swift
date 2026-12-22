import Foundation

// Drawing stays within a fixed panel, so animation never moves keyboard focus.
struct IslandMotion {
    let width: Double
    let height: Double
    let content: Double
    let catScale: Double
    let catCenter: Double

    static let duration = 0.30

    private static func clamp(_ value:Double) -> Double { min(1,max(0,value)) }
    private static func easeOut(_ t:Double) -> Double { 1 - pow(1-clamp(t),3) }
    private static func smooth(_ t:Double) -> Double {
        let v = clamp(t)
        return v*v*(3-2*v)
    }

    static func sample(elapsed:Double, reduced:Bool) -> IslandMotion {
        let t = reduced ? duration : max(0,elapsed)
        let grow = easeOut(t/0.095)
        let stretch = smooth((t-0.085)/0.215)
        let circle = 9+41*grow
        let width = circle + 200*stretch
        // Cat begins in the circle and moves left as the pill expands.
        return IslandMotion(width:width,height:circle,
            content:smooth((t-0.13)/0.17),catScale:0.6+0.4*grow,
            catCenter:125+(33-125)*stretch)
    }
}
