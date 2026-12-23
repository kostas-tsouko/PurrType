// Diagnostics ring buffer: metrics-only events, bounded size, most recent kept.

for i in 0..<150 { Diagnostics.event("test", "i=\(i)") }
let diagEvents = Diagnostics.recentEvents()
precondition(diagEvents.count == Diagnostics.ringLimit, "ring buffer is bounded")
precondition(diagEvents.last?.contains("i=149") == true, "ring keeps the most recent events")
precondition(diagEvents.first?.contains("i=50") == true, "ring drops the oldest events")
print("Diagnostics ring buffer checks passed.")
