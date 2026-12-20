import Foundation
import Testing
@testable import AhaJieyu

@Suite("miniMaxTTSRequestBody")
struct MiniMaxTTSBodyTests {
    @Test("native t2a_v2 body has model, text, voice_id, mp3 format, non-streaming")
    func body() {
        let body = miniMaxTTSRequestBody(model: "speech-02-turbo", text: "hello", voiceId: "female-tianmei")
        #expect(body["model"] as? String == "speech-02-turbo")
        #expect(body["text"] as? String == "hello")
        #expect(body["stream"] as? Bool == false)
        let vs = body["voice_setting"] as? [String: Any]
        #expect(vs?["voice_id"] as? String == "female-tianmei")
        let as_ = body["audio_setting"] as? [String: Any]
        #expect(as_?["format"] as? String == "mp3")
    }
}

@Suite("decodeHexAudio")
struct DecodeHexAudioTests {
    @Test("decodes upper and lower case hex into bytes")
    func decodes() throws {
        #expect(try decodeHexAudio("48656C6C6F") == Data("Hello".utf8))
        #expect(try decodeHexAudio("48656c6c6f") == Data("Hello".utf8))
    }

    @Test("rejects odd length, non-hex characters, and empty input")
    func rejects() {
        #expect((try? decodeHexAudio("abc")) == nil)
        #expect((try? decodeHexAudio("zz")) == nil)
        #expect((try? decodeHexAudio("")) == nil)
    }
}
