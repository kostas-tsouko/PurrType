// Deterministic substitute for the MLX stream, including its ignored-after-EOS behavior.
final class MockStream: StreamReader {
    var ended = false
    var tokenCount = 0
    var transcript = ""
    var seen = [Float]()
    var finalizations = 0
    var stopAt: Int?
    var empty = false
    init(stopAt:Int? = nil, empty:Bool = false) { self.stopAt = stopAt; self.empty = empty }
    func ingest(_ audio:[Float]) {
        guard !ended else { return }
        seen += audio
        tokenCount = seen.count/1280
        if let stopAt, seen.count >= stopAt {
            ended = true
            transcript = "Let's do a better formatting right now. Okay. So let's say that we"
        }
    }
    func finalize() {
        guard !ended else { return }
        finalizations += 1
        if !empty { transcript = seen.last == 0.9 ? "last word" : "First sentence.\n\nSecond sentence." }
    }
}

func testRecordings() throws {
    for size in [8001,30*16000,60*16000,120*16000+17,240*16000] {
        let engine = MockStream()
        let stream = DictationStream { engine }
        var signal = [Float](repeating:0.1,count:size)
        if size > 200000 { signal.replaceSubrange(80000..<200000,with:repeatElement(Float.zero,count:120000)) }
        for start in stride(from:0,to:size,by:997) {
            try stream.append(Array(signal[start..<min(size,start+997)]),batching:start > size-25000)
        }
        let output = try stream.finish(flushed:[0.9],expectedFrames:size+1)
        precondition(output.status == .final && output.text == "last word")
        precondition(engine.seen == signal+[0.9] && engine.finalizations == 1)
        do { _ = try stream.finish(flushed:[],expectedFrames:0); fatalError("double finish") }
        catch StreamFault.closed {}
    }
    var runs = [MockStream]()
    let early = DictationStream {
        let model = MockStream(stopAt:runs.isEmpty ? 3840 : nil)
        runs.append(model)
        return model
    }
    let audio = [Float](repeating:0.1,count:160000)+[0.9]
    try early.append(audio)
    let recovered = try early.finish(flushed:[],expectedFrames:audio.count)
    precondition(runs[0].transcript == "Let's do a better formatting right now. Okay. So let's say that we")
    precondition(recovered.status == .replayed && recovered.requiresReview && recovered.text.hasSuffix("last word"))
    precondition(runs.dropFirst().flatMap(\.seen) == audio)
    let broken = DictationStream { MockStream(stopAt:3840) }
    try broken.append(audio)
    let failed = try broken.finish(flushed:[],expectedFrames:audio.count)
    precondition(failed.status == .incomplete && failed.requiresReview)
    let empty = DictationStream { MockStream(empty:true) }
    try empty.append(audio)
    do { _ = try empty.finish(flushed:[],expectedFrames:audio.count); fatalError("unreported empty recognition") }
    catch StreamFault.empty {}
    let mismatch = DictationStream { MockStream() }
    try mismatch.append(audio)
    do { _ = try mismatch.finish(flushed:[],expectedFrames:audio.count+5000); fatalError("missing frames accepted") }
    catch StreamFault.frameMismatch {}
    let silent = DictationStream { MockStream(empty:true) }
    try silent.append([Float](repeating:0,count:16000))
    let silence = try silent.finish(flushed:[],expectedFrames:16000)
    precondition(silence.text.isEmpty)
    var flow = SessionFlow()
    let a = UUID(), b = UUID()
    precondition(flow.begin(a) && !flow.begin(b))
    precondition(!flow.advance(a,to:.delivering))
    precondition(flow.advance(a,to:.draining))
    flow.reset()
    precondition(flow.begin(b) && !flow.advance(a,to:.transcribed))
    for step in [SessionFlow.Phase.draining,.transcribed,.formatted,.delivering] {
        precondition(flow.advance(b,to:step) && !flow.advance(b,to:step))
    }
    let full = "one\ntwo\n🤖"
    precondition(!ClipboardGuard.ready(full,readBack:"one",staged:1,current:1))
    precondition(!ClipboardGuard.ready(full,readBack:full,staged:1,current:2))
    precondition(ClipboardGuard.ready(full,readBack:full,staged:1,current:1))
    // Hallucination guard: text produced from pure silence is never
    // auto-delivered — the take is marked incomplete for review.
    let hallucination = DictationStream { MockStream() }
    try hallucination.append([Float](repeating:0,count:16000))
    let guarded = try hallucination.finish(flushed:[],expectedFrames:16000)
    precondition(guarded.status == .incomplete && guarded.requiresReview,
                 "silence with text must be marked incomplete, never auto-delivered")
    // Stale session tokens can never advance or restart a take.
    var stale = SessionFlow()
    let firstToken = UUID(), secondToken = UUID()
    precondition(stale.begin(firstToken))
    precondition(stale.advance(firstToken,to:.draining))
    stale.reset()
    precondition(!stale.advance(firstToken,to:.transcribed), "reset session rejects stale tokens")
    precondition(stale.begin(secondToken))
    precondition(!stale.advance(firstToken,to:.draining), "old token cannot advance a new take")
    precondition(stale.advance(secondToken,to:.draining))
    precondition(!stale.advance(secondToken,to:.formatted), "phase skips are rejected")
    precondition(stale.advance(secondToken,to:.transcribed))
    precondition(!stale.advance(secondToken,to:.transcribed), "double advance is rejected")
    print("Audio lengths, pauses, flush, early EOS, replay, failures, session order and clipboard checks passed.")
}
try testRecordings()
func testCancellation() async throws {
    let task = Task.detached {
        let reader = MockStream()
        let decoder = DictationStream { reader }
        try decoder.append([Float](repeating:0.1,count:4800))
        withUnsafeCurrentTask { $0?.cancel() }
        do { _ = try decoder.finish(flushed:[0.9],expectedFrames:4801); fatalError("cancelled take finalized") }
        catch is CancellationError { precondition(reader.finalizations == 0) }
    }
    try await task.value
    print("Cancellation check passed.")
}
try await testCancellation()
