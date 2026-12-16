import NaturalLanguage

final class SystemTokenizer: EnglishTokenizer {
  let recognizesNumericTokens = false
  private lazy var tagger = NLTagger(tagSchemes: [.nameTypeOrLexicalClass])

  // Finish the combined pass before running an independent lexical pass.
  // Match exact spans so a different segmentation cannot shift neighboring tags.
  static func recoverWordClasses(_ tokens: [MToken], in text: String) {
    var missing: [Range<String.Index>: MToken] = [:]
    for token in tokens where token.tag == .other || token.tag == .otherWord {
      missing[token.tokenRange] = token
    }
    guard !missing.isEmpty else { return }

    let parser = NLTagger(tagSchemes: [.lexicalClass])
    let range = text.startIndex..<text.endIndex
    parser.string = text
    parser.setLanguage(.english, range: range)
    parser.enumerateTags(in: range, unit: .word, scheme: .lexicalClass) { tag, span in
      if let tag, tag != .other, tag != .otherWord {
        missing[span]?.tag = tag
      }
      return true
    }
  }

  func tokenize(_ text: String) -> [MToken] {
    var mutableTokens: [MToken] = []

    // Tokenize and perform part-of-speech tagging
    tagger.string = text
    tagger.setLanguage(.english, range: text.startIndex..<text.endIndex)
    let options: NLTagger.Options = []
    tagger.enumerateTags(
      in: text.startIndex..<text.endIndex,
      unit: .word,
      scheme: .nameTypeOrLexicalClass,
      options: options) { tag, tokenRange in
      if let tag = tag {
        let word = String(text[tokenRange])
        if tag == .whitespace, let lastToken = mutableTokens.last {
          lastToken.whitespace = word
        } else {
          mutableTokens.append(MToken(text: word, tokenRange: tokenRange, tag: tag, whitespace: ""))
        }
      }

      return true
    }

    Self.recoverWordClasses(mutableTokens, in: text)
    return mutableTokens
  }
}
