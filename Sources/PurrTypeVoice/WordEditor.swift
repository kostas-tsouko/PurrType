import SwiftUI

struct WordEditor: View {
    @ObservedObject var prefs: Preferences
    @State private var written = ""
    @State private var editing: UUID?
    @State private var expanded = false
    private var heard:String { VoiceWord.phrase(prefs.heard) }
    private var replacement:String { written.trimmingCharacters(in:.whitespacesAndNewlines) }
    private var duplicate:Bool {
        prefs.words.contains { $0.id != editing && $0.heard.caseInsensitiveCompare(heard) == .orderedSame }
    }
    private func clear() {
        prefs.heard = ""
        written = ""
        editing = nil
        prefs.wordHint = ""
    }
    private func save() {
        let item = VoiceWord(id:editing ?? UUID(),heard:heard,written:replacement)
        if let index = prefs.words.firstIndex(where:{ $0.id == editing }) {
            prefs.words[index] = item
        } else { prefs.words.append(item) }
        clear()
    }
    var body: some View {
        DisclosureGroup(isExpanded:$expanded) {
            VStack(alignment:.leading,spacing:9) {
                Text("Record a word or type what Voxtral hears. Only the text pair is saved on this Mac. Applies to Smart and Clean.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                TextField("Write as, e.g. PurrType",text:$written).disabled(prefs.learning)
                HStack {
                    TextField("Heard as, e.g. purr type",text:$prefs.heard).disabled(prefs.learning)
                    Button {
                        prefs.recordWord?()
                    } label: {
                        Label(prefs.learning ? "Stop" : "Record",systemImage:prefs.learning ? "stop.fill" : "mic.fill")
                    }.disabled(!prefs.modelReady || !prefs.microphone || prefs.wordProcessing)
                }
                if !prefs.wordHint.isEmpty { Text(prefs.wordHint).font(.caption).foregroundStyle(.secondary) }
                if duplicate { Text("Already saved. Edit the existing entry below.").font(.caption) }
                if heard.count > 120 || replacement.count > 500 {
                    Text("Use up to 120 characters for the phrase and 500 for the result.").font(.caption)
                }
                HStack {
                    Button(editing == nil ? "Save keyword" : "Update keyword",action:save)
                        .buttonStyle(.borderedProminent)
                        .disabled(prefs.learning || duplicate || heard.isEmpty || replacement.isEmpty || heard.count > 120 || replacement.count > 500)
                    Button("Clear",action:clear).disabled(prefs.learning)
                }.controlSize(.small)
                ForEach(prefs.words) { word in
                    HStack {
                        Text(word.heard).foregroundStyle(.secondary).lineLimit(1)
                        Image(systemName:"arrow.right").font(.caption)
                        Text(word.written).lineLimit(1)
                        Spacer()
                        Button("Edit") {
                            editing = word.id
                            prefs.heard = word.heard
                            written = word.written
                            prefs.wordHint = ""
                        }
                        Button(role:.destructive) {
                            if editing == word.id { clear() }
                            prefs.words.removeAll { $0.id == word.id }
                        } label: { Image(systemName:"trash") }.help("Remove keyword")
                    }.controlSize(.small).disabled(prefs.learning)
                }
            }.padding(.top,8)
        } label: {
            Label("Voice keywords (\(prefs.words.count))",systemImage:"waveform.badge.plus").font(.headline)
        }.padding(12).background(Color.purple.opacity(0.08),in:RoundedRectangle(cornerRadius:12))
    }
}
