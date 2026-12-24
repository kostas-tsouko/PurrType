import Foundation

let sample = "Um, I click save once and I get two POST requests. Actually, wait, it only happens after I reopen the modal. Can you, um, check if we're registering the handler twice? Don't just debounce it."
let vocabulary = Vocabulary([])
let clock = ContinuousClock()
for copies in [1, 5, 10] {
    let input = Array(repeating: sample, count: copies).joined(separator: " ")
    var times = [Double]()
    for iteration in 0...101 {
        let duration = clock.measure {
            let result = FinalText.prepare(raw: input, mode: "cleanup", vocabulary: vocabulary)
            precondition(!result.usedRaw && !result.text.isEmpty)
        }
        if iteration > 0 {
            let parts = duration.components
            times.append(Double(parts.seconds) * 1000 + Double(parts.attoseconds) / 1e15)
        }
    }
    times.sort()
    print(input.split(separator: " ").count, "words, median ms", times[50], "p95 ms", times[95])
}
