import Foundation
import Testing
@testable import MisakiKit

@Test(arguments: [false, true])
func markupAfterMultiUnitCharacters(bundled: Bool) throws {
  let g2p = try engine(bundled)
  for text in ["Great 👍 [Kokoro](/kˈOkəɹO/) models.", "a\r\nb\r\n[Kokoro](/kˈOkəɹO/) models.",
               "👩‍👩‍👧 é 😀 [Kokoro](/kˈOkəɹO/) models."] {
    let (phones, tokens) = g2p.phonemize(text: text)
    #expect(phones.hasSuffix("kˈOkəɹO mˈɑdᵊlz."), "\(phones)")
    #expect(tokens.suffix(3).map { String(text[$0.tokenRange]) } == ["Kokoro", "models", "."])
  }
}

@Test(arguments: [false, true])
func markupCoversPhrasesAndPartsOfWords(bundled: Bool) throws {
  let g2p = try engine(bundled)
  let (phrase, tokens) = g2p.phonemize(text: "[New York](/nˈu jˈɔɹk/) is big")
  #expect(phrase == "nˈu jˈɔɹk ɪz bˈɪɡ")
  #expect(tokens.map(\.text) == ["New York", "is", "big"])
  #expect(g2p.phonemize(text: "[Misaki](/misˈɑki/)'s car").0 == "misˈɑkiz kˈɑɹ")
  #expect(g2p.phonemize(text: "[Misaki](/misˈɑki/)’s car").0 == "misˈɑkiz kˈɑɹ")
  #expect(g2p.phonemize(text: "[Hello](0) world!").0 == "həlˌO wˈɜɹld!")
}

@Test(arguments: [false, true])
func markupOnPartOfATokenLeavesNoArtifacts(bundled: Bool) throws {
  let g2p = try engine(bundled)
  for (text, phones) in [
    ("[Prof](/x/). Smith", "x smˈɪθ"), ("[Dr](/x/). Smith", "x smˈɪθ"), ("[U.S](/x/). army", "x ˈɑɹmi"),
    ("[3](/x/):47 now", "x fˈɔɹTi sˈɛvən nˈW"), ("3:[47](/x/) now", "θɹˈi x nˈW"),
    ("[Misaki](/x/).", "x.")
  ] {
    let (result, tokens) = g2p.phonemize(text: text)
    #expect(result == phones, "\(text)")
    for token in tokens { #expect(String(text[token.tokenRange]) == token.text) }
  }
}

@Test(arguments: [false, true])
func rangesReferToTheOriginalText(bundled: Bool) throws {
  let g2p = try engine(bundled)
  let texts = ["  Hello world  ", "Say [Misaki](/misˈɑki/) now please", "[a](/x/)[b](/y/) [Hello](0)  there",
               "\n😀 don’t [New York](/nˈu/)'s and/or $4.99, a\r\nb", "[one](/x/) [two](bad) [three](+2)", ""]
  for text in texts + texts.map({ NSString(string: $0) as String }) {
    let tokens = g2p.phonemize(text: text).1
    for token in tokens { #expect(String(text[token.tokenRange]) == token.text, "\(text)") }
    for (left, right) in zip(tokens, tokens.dropFirst()) {
      #expect(left.tokenRange.upperBound <= right.tokenRange.lowerBound)
    }
  }
}

@Test(arguments: [false, true])
func randomMarkupNeverCrashes(bundled: Bool) throws {
  let g2p = try engine(bundled)
  let pieces = ["👍", "\r\n", "\n", " ", "  ", "é", "e\u{301}", "[", "]", "(", ")", "/", "[Kokoro](/kˈO/)", "[a b](2)", "[c](#&#)",
                "[👍](/x/)", "word", "don’t", "'s", "$", "4.99", "1,000", "-", "—", ".", "“", "”", "3:47", "\u{200D}", "\u{301}"]
  var seed: UInt64 = 42
  func random(_ limit: Int) -> Int {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    return Int((seed >> 33) % UInt64(limit))
  }
  for _ in 0..<1_500 {
    let text = (0...random(12)).map { _ in pieces[random(pieces.count)] }.joined()
    for token in g2p.phonemize(text: text).1 { _ = text[token.tokenRange] }
    _ = g2p.phonemize(text: text, performPreprocess: false)
  }
}

@Test(arguments: [false, true])
func endingsFollowTheMarkedSounds(bundled: Bool) throws {
  let g2p = try engine(bundled)
  for (text, phones) in [
    ("[walk](/wˈɔk/)ed", "wˈɔkt"), ("[plan](/plˈæn/)ed", "plˈænd"), ("[wait](/wˈAt/)ed", "wˈAtᵻd"),
    ("[Zel](/zˈɛl/)s", "zˈɛlz"), ("[Bach](/bˈɑk/)'s", "bˈɑks"), ("[walk](/wˈɔk/)ing", "wˈɔkɪŋ"),
    ("[do](/dˈO/)n't", "dˈOᵊnt"), ("[Zel](/zˈɛl/)'ve", "zˈɛləv"), ("[they](/ðA/)’re", "ðAəɹ"),
    ("[Jack](/ʤˈæk/)'d", "ʤˈækəd"), ("[James](/ʤˈAmz/)'d", "ʤˈAmzəd"), ("[Bob](/bˈɑb/)'d", "bˈɑbəd"), ("[we](/wi/)'d", "wid"),
    ("un[do](/dˈu/)", "dˈu"), ("[Zel](/zˈɛl/)qzx", "zˈɛl")
  ] {
    #expect(g2p.phonemize(text: text + " go").0 == phones + " ɡˌO", "\(text)")
  }
}

private final class RangeFallback: G2PFallback {
  var ranges: [Range<String.Index>] = []
  func phonemes(for token: MToken) -> (phonemes: String, rating: Int)? { ranges.append(token.tokenRange); return nil }
}

@Test(arguments: [false, true])
func fallbackReceivesRangesOfTheOriginalText(bundled: Bool) throws {
  for text in ["  Meet Zelvori now", "[Misaki](/misˈɑki/) met Zelvori now", "[Misaki](/misˈɑki/) met ZelvoriQwxz now"] {
    let fallback = RangeFallback()
    _ = try engine(bundled, fallback: fallback).phonemize(text: text)
    #expect(fallback.ranges.map { String(text[$0]) } == [text.contains("Qwxz") ? "ZelvoriQwxz" : "Zelvori"])
  }
}

@Test(arguments: [false, true])
func capitalsAfterMarkupAreLetters(bundled: Bool) throws {
  let g2p = try engine(bundled)
  #expect(g2p.phonemize(text: "[3](/θɹˈi/)D printing").0.hasPrefix("θɹˈidˈi "))
  #expect(g2p.phonemize(text: "[vitamin](/vˈITəmən/)D now").0.hasPrefix("vˈITəməndˈi "))
  #expect(g2p.phonemize(text: "[iPhone](/ˈIfˌOn/)S case").0.hasPrefix("ˈIfˌOnˈɛs "))
  #expect(g2p.phonemize(text: "[WALK](/wˈɔk/)ED now").0.hasPrefix("wˈɔkt "))
}

@Test(arguments: [false, true])
func contractionsAfterLongVowels(bundled: Bool) throws {
  let g2p = try engine(bundled, british: true)
  for (text, phones) in [("[we](/wˈiː/)'ve", "wˈiːv"), ("[you](/juː/)'ll", "juːl"), ("[fire](/fˈIə/)'ll", "fˈIəl"),
                         ("[Zel](/zˈɛl/)'ll", "zˈɛləl"), ("[car](/kˈɑː/)s", "kˈɑːz")] {
    #expect(g2p.phonemize(text: text + " go").0.hasPrefix(phones + " "), "\(text)")
  }
}

@Test(arguments: [false, true])
func partialStressMarksSpanTheWholeWord(bundled: Bool) throws {
  let text = "See [wal](2)king now"
  let token = try #require(engine(bundled).phonemize(text: text).1.first { $0.text == "walking" })
  #expect(text[token.tokenRange] == "wal](2)king")
}
