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
        // Line and paragraph breaks have their own tags, and several gaps can follow one word.
        // The tagger also counts the zero-width space, which `isWhitespace` does not.
        if tag == .whitespace || word.allSatisfy(\.isWhitespace) {
          mutableTokens.last?.whitespace += word
        } else {
          mutableTokens.append(MToken(text: word, tokenRange: tokenRange, tag: tag, whitespace: ""))
        }
      }

      return true
    }

    Self.recoverWordClasses(mutableTokens, in: text)
    // The tagger takes "%", "&" and "@" for punctuation, which is silent. They are read as words.
    for token in mutableTokens where Lexicon.symbolSet[token.text] != nil { token.tag = .otherWord }
    // NLTagger may already have grouped some or all of a time. Merge only
    // complete spans so adjacent punctuation and the final whitespace survive.
    var result: [MToken] = []
    var i = 0
    while i < mutableTokens.count {
      let token = mutableTokens[i]
      let start = token.tokenRange.lowerBound
      if let time = clockTime(in: text, at: start) {
        var last = i
        while last + 1 < mutableTokens.count && mutableTokens[last].tokenRange.upperBound < time.end {
          last += 1
        }
        if mutableTokens[last].tokenRange.upperBound == time.end {
          token.kind = time.kind
          token.tag = .number
          token.tokenRange = start..<time.end
          token.text = String(text[token.tokenRange])
          token.whitespace = mutableTokens[last].whitespace
          i = last
        }
      }
      result.append(token)
      // Before a digit the tagger keeps the full stop in the number: "It costs $4.99. 10 people came."
      if token.kind == .plain, token.text.last == ".", token.text.contains(where: \.isNumber),
         token.text.allSatisfy({ $0.isNumber || $0 == "," || $0 == "." }) {
        let dot = text.index(before: token.tokenRange.upperBound)
        result.append(MToken(text: ".", tokenRange: dot..<token.tokenRange.upperBound,
                             tag: .sentenceTerminator, whitespace: token.whitespace))
        token.text.removeLast()
        token.tokenRange = token.tokenRange.lowerBound..<dot
        token.whitespace = ""
      }
      i += 1
    }
    return result
  }
}
