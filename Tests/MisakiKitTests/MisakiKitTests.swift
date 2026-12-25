import Foundation
import Testing
@testable import MisakiKit

let texts: [(originalText: String, britishPhonetization: String, americanPhoneitization: String)] = [
  ("[Misaki](/misˈɑki/) is a G2P engine designed for [Kokoro](/kˈOkəɹO/) models.",
   "misˈɑki ɪz ɐ ʤˈiːtəpˈiː ˈɛnʤɪn dɪzˈInd fɔː kˈOkəɹO mˈɒdᵊlz.",
   "misˈɑki ɪz ɐ ʤˈitəpˈi ˈɛnʤən dəzˈInd fɔɹ kˈOkəɹO mˈɑdᵊlz."),
  ("“To James Mortimer, M.R.C.S., from his friends of the C.C.H.,” was engraved upon it, with the date “1884.”",
   "“tə ʤˈAmz mˈɔːtɪmə, ˌɛmˌɑːsˌiːˈɛs, fɹɒm hɪz fɹˈɛndz ɒv ðə sˌiːsˌiːˈAʧ,” wɒz ɪnɡɹˈAvd əpˈɒn ɪt, wɪð ðə dˈAt “ˌAtˈiːn ˈAti fˈɔː.”",
   "“tə ʤˈAmz mˈɔɹTəməɹ, ˌɛmˌɑɹsˌiˈɛs, fɹʌm hɪz fɹˈɛndz ʌv ðə sˌisˌiˈAʧ,” wʌz ɪnɡɹˈAvd əpˈɑn ɪt, wɪð ðə dˈAt “ˌAtˈin ˈATi fˈɔɹ.”")
]

/// Upstream's tests relied on its BART for "Mortimer" (the only word not in the lexicon); the fork's answers are
/// fixed here, taken from the expected strings, because the real network now lives in MisakiCoreAIFallback.
private struct MortimerFallback: G2PFallback {
  let british: Bool
  func phonemes(for token: MToken) -> (phonemes: String, rating: Int)? {
    token.text == "Mortimer" ? (british ? "mˈɔːtɪmə" : "mˈɔɹTəməɹ", 1) : nil
  }
}

@Test func testStrings_BritishPhonetization() async throws {
  let englishG2P = EnglishG2P(british: true, fallback: MortimerFallback(british: true))
  
  for pair in texts {
    #expect(englishG2P.phonemize(text: pair.0).0 == pair.1)
  }
}

@Test func testStrings_AmericanPhonetization() async throws {
  let englishG2P = EnglishG2P(british: false, fallback: MortimerFallback(british: false))

  for pair in texts {
    #expect(englishG2P.phonemize(text: pair.0).0 == pair.2)
  }
}

// Retokenize Currency Index Fix Tests
@Test func testRetokenize_CurrencyWithFollowingTokens() async throws {
  let englishG2P = EnglishG2P(british: true)
  let (result, _) = englishG2P.phonemize(text: "$50 is the price for this item")
  #expect(!result.isEmpty)
  #expect(result.contains("dˈɒlə"))  // "dollar" phoneme should be present
}

// Currency appearing mid-sentence with multiple tokens before and after
@Test func testRetokenize_CurrencyInMiddleOfSentence() async throws {
  let englishG2P = EnglishG2P(british: false)
  let (result, _) = englishG2P.phonemize(text: "The total cost was $100 and we paid it yesterday")
  #expect(!result.isEmpty)
  #expect(result.contains("dˈɑləɹz"))  // American "dollar" phoneme
}

// Multiple currency symbols trigger the currency code path multiple times
@Test func testRetokenize_MultipleCurrenciesInText() async throws {
  let englishG2P = EnglishG2P(british: true)
  let (result, _) = englishG2P.phonemize(text: "I exchanged $200 for €150 at the bank today")
  #expect(!result.isEmpty)
  #expect(result.contains("dˈɒlə"))    // "dollar" phoneme
  #expect(result.contains("jˈʊəɹQz"))  // "euro" phoneme
}

// MARK: - Fork: same phonemes as upstream 1.0.5 for every word the lexicon knows

private struct GoldenSentence: Decodable {
  let id: String
  let acc: String
  let ps: String
  let t: [[GoldenValue]]

  // Keep the original fixture intact. Version 1.0.5 dropped "twenty" in
  // compound twenties (also in years) and spoke the colon in 10:30.
  var expectedTokens: [[GoldenValue]] {
    var expected = t
    let corrections = ["h016": "21", "h021": "2024", "h024": "2025", "h067": "24"]
    if let number = corrections[id], let i = expected.firstIndex(where: { $0[0].string == number }),
       let phones = expected[i][1].string {
      expected[i][1] = .string("twˈɛnti " + phones)
    }
    if id == "h024", let i = expected.firstIndex(where: { $0[0].string == ":" }) {
      let reading = acc == "gb" ? "tˈɛn θˈɜːti" : "tˈɛn θˈɜɹTi"
      expected.replaceSubrange((i - 1)...(i + 1), with: [[.string("10:30"), .string(reading), .int(4)]])
    }
    // Upstream marks compound hyphens as pauses. The corpus uses double
    // hyphens for dashes and also includes numeric separators.
    for i in expected.indices.dropFirst().dropLast() where expected[i][0].string == "-" {
      if expected[i - 1][0].string?.last?.isLetter == true,
         let next = expected[i + 1][0].string?.first, next.isLetter || next.isNumber {
        expected[i][1] = .string(" ")
        // With the pause removed, these function words take their contextual forms.
        switch (expected[i - 1][0].string, expected[i + 1][0].string) {
        case ("the", "art"): expected[i - 1][1] = .string("ði")
        case ("in", "law"): expected[i - 1][1] = .string("ɪn")
        case ("to", _): expected[i - 1][1] = .string("tə")
        // The prefix has its own dictionary entry. Alone, "re" is the musical note.
        case ("re", _): expected[i - 1][1] = .string(acc == "gb" ? "ɹˌiː" : "ɹˌi")
        default: break
        }
      }
    }
    // Upstream glues the parts of a date such as 12/25/2024.
    for i in expected.indices.dropFirst().dropLast() where expected[i][0].string == "/" { expected[i][1] = .string(" ") }
    // Upstream put a space after silent sub-tokens: "doesn’t " and "fˈɜɹst ".
    for i in expected.indices {
      if let phones = expected[i][1].string, phones != " " {
        expected[i][1] = .string(phones.split(separator: " ").joined(separator: " "))
      }
    }
    // 1.0.5 dropped "%", "&" and "@". They are words now, and join the tokens that they touch.
    for (parts, reading) in Self.spokenSymbols["\(id)/\(acc)"] ?? [] {
      if let i = expected.indices.first(where: { expected[$0...].prefix(parts.count).map { $0[0].string } == parts }) {
        expected.replaceSubrange(i..<(i + parts.count), with: [[.string(parts.joined()), .string(reading), .int(3)]])
      }
    }
    for (word, reading) in Self.correctedReadings["\(id)/\(acc)"] ?? [] {
      if let i = expected.firstIndex(where: { $0[0].string == word }) { expected[i][1] = .string(reading) }
    }
    return expected
  }

  /// "org" is missing from the British dictionary.
  static let spokenSymbols: [String: [([String], String)]] = [
    "h011/us": [(["45", "%"], "fˈɔɹTi fˈIv pəɹsˈɛnt")],
    "h011/gb": [(["45", "%"], "fˈɔːti fˈIv pəsˈɛnt")],
    "h073/us": [(["anna", "@", "example.org"], "ˈɑnə æt ɪɡzˈæmpəl ˈɔɹɡ")],
    "h073/gb": [(["anna", "@", "example.org"], "ˈanə at ɪɡzˈɑːmpᵊl❓")],
    "h080/us": [(["R", "&", "D"], "ˈɑɹ ænd dˈi"), (["Q", "&", "A"], "kjˈu ænd ɐ"), (["AT", "&", "T"], "ˈæt ænd tˈi")],
    "h080/gb": [(["R", "&", "D"], "ˈɑː and dˈiː"), (["Q", "&", "A"], "kjˈuː and ɐ"), (["AT", "&", "T"], "ˈat and tˈiː")]
  ]

  /// Readings that 1.0.5 gets wrong, checked by hand: numbers, and function words that end a phrase
  /// ("a day like this.") and therefore take the dictionary's stressed "None" form.
  static let correctedReadings: [String: [(String, String)]] = [
    "h010/us": [("4.99", "fˈɔɹ dˈɑləɹz ænd nˈIndi nˈIn sˈɛnts")],
    "h010/gb": [("4.99", "fˈɔː dˈɒləz and nˈInti nˈIn sˈɛnts")],
    "h012/us": [("26.2", "twˈɛnti sˈɪks pYnt tˈu")],
    "h012/gb": [("26.2", "twˈɛnti sˈɪks pYnt tˈuː")],
    "h013/us": [("8,336,817", "ˈAt mˈɪljᵊn θɹˈi hˈʌndɹəd θˈɜɹTi sˈɪks θˈWzᵊnd ˈAt hˈʌndɹəd sˌɛvəntˈin")],
    "h013/gb": [("8,336,817", "ˈAt mˈɪljən θɹˈiː hˈʌndɹəd θˈɜːti sˈɪks θˈWzᵊnd ˈAt hˈʌndɹəd sˌɛvntˈiːn")],
    "h017/us": [("2,000,000", "tˈu mˈɪljᵊn pˈWndz")],
    "h017/gb": [("2,000,000", "tˈuː mˈɪljən pˈWndz")],
    "h074/us": [("999", "nˈIn hˈʌndɹəd nˈIndi nˈIn dˈɑləɹz")],
    "h074/gb": [("999", "nˈIn hˈʌndɹəd nˈInti nˈIn dˈɒləz")],
    "p366/us": [("d’ye", "dˈiji")],
    "p007/us": [("this", "ðˈɪs")], "p074/us": [("this", "ðˈɪs")],
    "p321/us": [("this", "ðˈɪs")], "p352/us": [("this", "ðˈɪs")],
    "p024/us": [("be", "bˈi")], "p078/us": [("be", "bˈi")],
    "p039/us": [("her", "hˌɜɹ")], "p134/us": [("her", "hˌɜɹ")], "p234/us": [("her", "hˌɜɹ")],
    "p284/us": [("her", "hˌɜɹ")], "h059/us": [("her", "hˌɜɹ")], "h059/gb": [("her", "hˌɜː")],
    "p248/us": [("could", "kˈʊd"), ("her", "hˌɜɹ")],
    "p056/us": [("these", "ðˈiz")], "p239/us": [("these", "ðˈiz")],
    "p132/us": [("had", "hˌæd")], "p213/us": [("gone", "ɡˈɔn")],
    "p208/us": [("There", "ðˈɛɹ")], "p402/us": [("There", "ðˈɛɹ")], "p261/us": [("there", "ðˈɛɹ")],
    "h041/us": [("there", "ðˈɛɹ")], "h041/gb": [("there", "ðˈɛː")],
    "p367/us": [("ye", "jˈi")], "p411/us": [("ye", "jˈi")]
  ]
}

private enum GoldenValue: Decodable, Equatable {
  case string(String), int(Int), null
  init(from decoder: Decoder) throws {
    let c = try decoder.singleValueContainer()
    if c.decodeNil() { self = .null } else if let i = try? c.decode(Int.self) { self = .int(i) } else { self = .string(try c.decode(String.self)) }
  }
  var string: String? { if case .string(let s) = self { s } else { nil } }
  var int: Int? { if case .int(let i) = self { i } else { nil } }
}

private func fixture(_ name: String) throws -> String {
  let url = try #require(Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Fixtures"))
  return try String(contentsOf: url, encoding: .utf8)
}

/// Corpus: Fixtures/*.tsv (420 prose sentences, 83 hard cases, 4 fixtures).
/// Golden file: tokens from upstream MisakiKit 1.0.5 (MLX BART fallback), text, phonemes, rating.
/// Fallback tokens have rating 1; compare all other tokens with the corrected expectations.
@Test func testLexiconWordsMatchUpstream() async throws {
  let golden = try fixture("golden-original-1.0.5.jsonl").split(separator: "\n").map {
    try JSONDecoder().decode(GoldenSentence.self, from: Data($0.utf8))
  }
  var texts: [String: String] = [:]
  for file in ["prose.tsv", "hard.tsv", "fixtures.tsv"] {
    for line in try fixture(file).split(separator: "\n") {
      let c = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
      texts[c[0]] = c[2]
    }
  }
  let us = EnglishG2P(british: false), gb = EnglishG2P(british: true)
  var checked = 0, skipped = 0, sentencesIdentical = 0
  var mismatches: [String] = []
  for s in golden {
    let (ps, tokens) = (s.acc == "gb" ? gb : us).phonemize(text: try #require(texts[s.id]))
    if ps == s.ps { sentencesIdentical += 1 }
    let expected = s.expectedTokens
    guard tokens.count == expected.count else { mismatches.append("\(s.id)/\(s.acc): \(tokens.count) tokens, expected \(expected.count)"); continue }
    // Function words ("in", "to") pick their reduction from the phonemes of the *next* word, so tokens right
    // before a fallback word legitimately differ when there is no fallback: skip a window of 2 around them.
    let fallbackAt = expected.indices.filter { expected[$0][2].int == 1 }
    for (i, (token, g)) in zip(tokens, expected).enumerated() {
      if g[2].int == 1 { skipped += 1; continue }  // went to upstream's BART
      if fallbackAt.contains(where: { abs($0 - i) <= 2 }) { skipped += 1; continue }
      checked += 1
      if token.text != g[0].string || token.phonemes != g[1].string {
        mismatches.append("\(s.id)/\(s.acc) '\(token.text)': \(token.phonemes ?? "nil") vs upstream \(g[1].string ?? "nil")")
      }
    }
  }
  print("lexicon-word tokens compared: \(checked), fallback tokens skipped: \(skipped), sentences fully identical: \(sentencesIdentical)/\(golden.count)")
  #expect(mismatches.isEmpty, "\(mismatches.count) differ, first: \(mismatches.prefix(10))")
  #expect(checked > 9_000)
}

// MARK: - Fallback hook, Unicode and punctuation

private struct StubFallback: G2PFallback {
  func phonemes(for token: MToken) -> (phonemes: String, rating: Int)? { ("<\(token.text)>", 1) }
}

private struct NilFallback: G2PFallback {
  func phonemes(for token: MToken) -> (phonemes: String, rating: Int)? { nil }
}

@Test func testWithoutFallbackUnknownWordIsUnk() async throws {
  let (ps, _) = EnglishG2P(british: false).phonemize(text: "Hello Zqxvbn.")
  #expect(ps.hasSuffix("❓."))
  let (custom, _) = EnglishG2P(british: false, unk: "?").phonemize(text: "Zqxvbn")
  #expect(custom == "?")
}

@Test func testNilFallbackBehavesLikeNone() async throws {
  let text = "Hello Zqxvbn, “naïve” café — Zelvori! Hello-Zqxvbn HelloZqxvbn 3Zqxvbn hello_zqxvbn Hello_Zqxvbn_cat"
  #expect(EnglishG2P(british: false, fallback: NilFallback()).phonemize(text: text).0
          == EnglishG2P(british: false).phonemize(text: text).0)
}

/// Compound tokens (camelCase, digits+letters, underscores): a fallback that declines must not change the result.
@Test func testDecliningFallbackOnCompoundTokens() async throws {
  for text in ["HelloZqxvbn", "3Zqxvbn", "hello_zqxvbn", "Hello_Zqxvbn_cat", "hello.zqxvbn"] {
    #expect(EnglishG2P(british: false, fallback: NilFallback()).phonemize(text: text).0
            == EnglishG2P(british: false).phonemize(text: text).0, "\(text)")
  }
}

private final class CountingFallback: G2PFallback, @unchecked Sendable {
  var calls: [String] = []
  func phonemes(for token: MToken) -> (phonemes: String, rating: Int)? { calls.append(token.text); return nil }
}

/// "Zqxvbn_Zelvori_Qwxz" has several unresolved sub-tokens; the declined compound is asked about once.
@Test func testDecliningFallbackAskedOncePerCompound() async throws {
  let counter = CountingFallback()
  _ = EnglishG2P(british: false, fallback: counter).phonemize(text: "Zqxvbn_Zelvori_Qwxz")
  #expect(counter.calls.count == 1, "\(counter.calls)")
}

@Test func testFallbackIsCalledOnlyForUnknownWords() async throws {
  let (ps, tokens) = EnglishG2P(british: false, fallback: StubFallback()).phonemize(text: "Hello Zqxvbn.")
  #expect(ps.contains("<Zqxvbn>"))
  #expect(!ps.contains("<Hello>"))
  #expect(tokens.contains { $0._.rating == 1 })
}

@Test func testUnicodeAndPunctuation() async throws {
  let g2p = EnglishG2P(british: false)
  for text in ["“Quoted,” she said… ‘really?’ — yes!", "naïve café résumé", "日本語 and emoji 🙂 mixed", "Hello,\nworld;  (parenthesis) \"plain quotes\"", ""] {
    let (ps, _) = g2p.phonemize(text: text)  // must not crash
    if text.isEmpty { #expect(ps.isEmpty) }
  }
  let (ps, _) = g2p.phonemize(text: "“Hello,” she said… really?!")
  #expect(ps.contains("“") && ps.contains("”") && ps.contains("…") && ps.contains("?!"))
  let stubbed = EnglishG2P(british: false, fallback: StubFallback()).phonemize(text: "Say “Zqxvbn,” naïvetéx — okay.").0
  #expect(stubbed.contains("“") && stubbed.contains("—"))
  #expect(stubbed.contains("<Zqxvbn>"))
}
