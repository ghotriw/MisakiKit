import Testing
@testable import MisakiKit

private final class RecordingFallback: G2PFallback {
  var words: [String] = []
  func phonemes(for token: MToken) -> (phonemes: String, rating: Int)? { words.append(token.text); return nil }
}

/// Cubic growth made this input take minutes. The generous limit only catches a return to it.
@Test(arguments: [false, true])
func longUnbrokenStringsStayFast(bundled: Bool) throws {
  let fallback = RecordingFallback()
  let g2p = try engine(bundled, fallback: fallback)
  let text = String(repeating: "q7", count: 2_000)
  let time = ContinuousClock().measure { _ = g2p.phonemize(text: text) }
  #expect(time < .seconds(20), "\(time)")
  #expect(fallback.words.count <= 1)
}

@Test func longestDictionaryWordIsStillFound() throws {
  let word = "pneumonoultramicroscopicsilicovolcanoconiosis"
  #expect(try engine(true).phonemize(text: word + "'s").1.allSatisfy { $0.phonemes?.isEmpty == false })
}
