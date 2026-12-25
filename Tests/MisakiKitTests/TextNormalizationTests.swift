import Foundation
import Testing
@testable import MisakiKit

@Test(arguments: [false, true])
func lineBreaksAreWhitespace(bundled: Bool) throws {
  let g2p = try engine(bundled)
  for gap in ["\n", "\n\n", "\r\n", " \n ", "\t"] {
    let (phones, tokens) = g2p.phonemize(text: "Hello\(gap)world")
    #expect(phones == "həlˈO\(gap)wˈɜɹld")
    #expect(tokens.map(\.text) == ["Hello", "world"])
  }
  #expect(g2p.phonemize(text: " \n Hello", performPreprocess: false).0 == "həlˈO")
}

@Test(arguments: [false, true])
func zeroWidthSpacesAreSilent(bundled: Bool) throws {
  let g2p = try engine(bundled)
  for text in ["Hello\u{200B} world", "Hello,\u{200B} world", "\u{200B}Hello world"] {
    #expect(!g2p.phonemize(text: text).0.contains("❓"), "\(text.debugDescription)")
  }
}

@Test(arguments: [false, true])
func typographicAndStraightQuotesSoundTheSame(bundled: Bool) throws {
  let g2p = try engine(bundled)
  for text in ["I don't know", "we're", "rock'n'roll", "Dinah'll go", "d'ye", "y'all's", "O'Neil", "the boys' toys"] {
    #expect(g2p.phonemize(text: text).0 == g2p.phonemize(text: text.replacingOccurrences(of: "'", with: "’")).0, "\(text)")
  }
  #expect(g2p.phonemize(text: "the “apple”").0 == "ði “ˈæpᵊl”")
}

@Test(arguments: [false, true])
func silentPartsAddNoSpaces(bundled: Bool) throws {
  let g2p = try engine(bundled)
  #expect(g2p.phonemize(text: "I don’t know").0 == "ˌI dˈOnt nˈO")
  #expect(g2p.phonemize(text: "1st").0 == "fˈɜɹst")
  #expect(g2p.phonemize(text: "and/or").0 == "ænd ɔɹ")
}

@Test(arguments: [false, true])
func combiningAccentsSoundLikeComposedLetters(bundled: Bool) throws {
  let g2p = try engine(bundled)
  for text in ["café now", "résumés", "naïve", "Zelvéri now", "déjà vu", "caféBar", "é"] {
    let composed = text.precomposedStringWithCanonicalMapping, decomposed = text.decomposedStringWithCanonicalMapping
    let (phones, tokens) = g2p.phonemize(text: decomposed)
    #expect(phones == g2p.phonemize(text: composed).0, "\(text)")
    #expect(tokens.map { $0.text + $0.whitespace }.joined() == decomposed)
  }
}

@Test(arguments: [false, true])
func symbolsAreReadAsWords(bundled: Bool) throws {
  let g2p = try engine(bundled)
  for (text, words) in [
    ("It rose 5% today.", "It rose 5 percent today."), ("It rose 12.5%.", "It rose 12.5 percent."),
    ("Fish & chips", "Fish and chips"), ("2 + 2", "2 plus 2"), ("me @ home", "me at home")
  ] {
    #expect(g2p.phonemize(text: text).0 == g2p.phonemize(text: words).0, "\(text)")
  }
}
