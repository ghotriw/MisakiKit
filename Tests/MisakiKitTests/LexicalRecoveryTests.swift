import Foundation
import NaturalLanguage
import Testing
@testable import MisakiKit

@Test func missingWordClassesRecoverFromSentenceContext() throws {
  for (text, article) in [
    ("Yet if you should forget me for a while", "a"),
    ("A vestige of the thoughts that once I had,", "A"),
    ("It was snowing again. Gentle six-pointed flakes from a picture book, settling on her jacket sleeve.", "a")
  ] {
    let range = try #require(text.range(of: article + " ", options: .backwards))
    let word = range.lowerBound..<text.index(after: range.lowerBound)
    for tag in [NLTag.other, .otherWord] {
      let token = MToken(text: article, tokenRange: word, tag: tag, whitespace: "")
      SystemTokenizer.recoverWordClasses([token], in: text)
      #expect(token.tag == .determiner)
    }
  }
}

@Test func recognizedNamesSurviveMissingNeighborTags() throws {
  let text = "Rossetti wrote a poem."
  let name = MToken(text: "Rossetti", tokenRange: try #require(text.range(of: "Rossetti")), tag: .personalName, whitespace: "")
  let article = MToken(text: "a", tokenRange: try #require(text.range(of: "a")), tag: .otherWord, whitespace: "")
  let noun = MToken(text: "poem", tokenRange: try #require(text.range(of: "poem")), tag: .other, whitespace: "")
  SystemTokenizer.recoverWordClasses([name, article, noun], in: text)
  #expect(name.tag == .personalName)
  #expect(article.tag == .determiner)
  #expect(noun.tag == .noun)
}
