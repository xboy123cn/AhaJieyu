import Foundation
import Testing
@testable import AhaJieyu

@Suite("VoiceOption")
struct VoiceOptionTests {
    @Test("resolve finds a MiniMax voice and marks its kind")
    func resolveMiniMax() {
        let v = VoiceOption.resolve(id: "female-tianmei")
        #expect(v.kind == .miniMax)
        #expect(v.voiceId == "female-tianmei")
    }

    @Test("unknown id falls back to the safe system default")
    func fallback() {
        #expect(VoiceOption.resolve(id: "no-such-voice").id == "systemDefault")
    }

    @Test("an English MiniMax voice exists for reading example sentences")
    func englishVoice() {
        #expect(VoiceOption.all.contains {
            $0.voiceId == "English_Graceful_Lady" && $0.language == "en"
        })
    }

    @Test("enough MiniMax and system-premium voices are offered")
    func counts() {
        #expect(VoiceOption.all.filter { $0.kind == .miniMax }.count >= 4)
        #expect(VoiceOption.all.filter { $0.kind == .systemHighQuality }.count >= 2)
    }

    @Test("every voice has a unique id")
    func uniqueIDs() {
        let ids = VoiceOption.all.map(\.id)
        #expect(Set(ids).count == ids.count)
    }
}
