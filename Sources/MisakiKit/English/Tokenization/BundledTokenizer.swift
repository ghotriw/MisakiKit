import Foundation
import NaturalLanguage

struct BundledTokenizer: EnglishTokenizer {
  let recognizesNumericTokens = true
  private let tagger: PerceptronTagger
  private let isPlainWord: (String) -> Bool

  // Stored, because a regex literal inside `tokenize` would be parsed again on every call.
  // Keep recognized titles, dotted initials and temperatures intact through retokenization.
  private let abbreviation = #/((?:(?:Mr|Mrs|Ms|Dr|Prof|Sr|Jr|St)\.|(?:[A-Z]\.){2,}|[ap]\.m\.|(?:[Vv]s|[Ee]tc|[Aa]pprox)\.|[Ee]\.g\.|[Ii]\.e\.)(?![\p{L}\d])|No\.(?=[ \t\u{A0}]?\d))/#
  // A grouping comma or apostrophe must introduce exactly three digits. Match the unit separately
  // so temperatures and standalone numbers use the same numeric grammar.
  private let number = #/-?(?:(?:\d{1,3}(?:(?:,\d{3}(?!\d))+|(?:['’]\d{3}(?!\d))+)|\d+)(?:\.\d+)?|\.\d+)/#
  private let unit = #/°[CF](?![\p{L}\d])/#

  init(british: Bool = false) throws {
    tagger = try PerceptronTagger.shared.get()
    let golds = PronunciationDictionary.shared(british: british).golds
    isPlainWord = { golds[$0] == nil && golds[$0.lowercased()] != nil }
  }

  // Preserve original string indices and whitespace for pronunciation annotations and timing.
  func tokenize(_ text: String) -> [MToken] {
    var tokens: [MToken] = []
    var start = 0
    var index = text.startIndex
    while index < text.endIndex {
      let first = text[index]
      let lower = index
      text.formIndex(after: &index)
      if first.isWhitespace {
        tokens.last?.whitespace.append(first)
        continue
      }
      var tag: NLTag?
      var kind: TokenKind = .plain
      // A hyphen inside a word or a range (A-5, 5-10) stays a separator.
      let unaryMinus = first == "-" &&
        (lower == text.startIndex || text[text.index(before: lower)].isWhitespace ||
          "([{=:+,".contains(text[text.index(before: lower)]))
      if first.isNumber || first == "." || unaryMinus,
         let match = text[lower...].prefixMatch(of: number) {
        index = match.range.upperBound
        tag = .number
      }
      if let time = clockTime(in: text, at: lower) {
        kind = time.kind
        index = time.end
        tag = .number
      } else if tag == .number, index < text.endIndex, text[index] == "°",
         let suffix = text[index...].prefixMatch(of: unit) {
        kind = .temperature(value: String(text[lower..<index]),
                            unit: suffix.output.last == "C" ? .celsius : .fahrenheit)
        index = suffix.range.upperBound
      } else if first.isLetter || first.isNumber || tag == .number {
        while index < text.endIndex {
          let c = text[index]
          // Keep the groups of a number that follows a letter together: "CHF1,000".
          if c.isNumber, text[text.index(before: index)].isLetter, let match = text[index...].prefixMatch(of: number) {
            index = match.range.upperBound
            continue
          }
          if !c.isLetter && !c.isNumber {
            let next = text.index(after: index)
            guard next < text.endIndex else { break }
            let apostrophe = (c == "'" || c == "’") && text[next].isLetter
            let decimal = c == "." && text[text.index(before: index)].isNumber && text[next].isNumber
            if !apostrophe && !decimal { break }
          }
          text.formIndex(after: &index)
        }
        if index < text.endIndex, text[index] == ".",
           let match = text[lower...].prefixMatch(of: abbreviation),
           text[match.range] != "No." || !AbbreviationRules.startsStatement(after: tokens) {
          kind = .abbreviation
          index = match.range.upperBound
          tag = .personalName
        }
        if first.isNumber { tag = .number }
      } else if Lexicon.currencies[String(first)] != nil || Lexicon.symbolSet[String(first)] != nil {
        tag = .otherWord
      } else if "-–—".contains(first) {
        tag = .dash
      } else {
        tag = .punctuation
      }
      let span = lower..<index
      let token = MToken(text: String(text[span]), tokenRange: span, tag: tag, whitespace: "")
      tokens.append(token)
      token.kind = kind
      if kind == .abbreviation {
        AbbreviationRules.apply(to: token, preceding: tokens[start...].dropLast(), following: text[index...])
      }
      if token.endsSentence || (tag == .punctuation && ".!?".contains(first)) {
        tagger.classify(tokens[start...], isPlainWord: isPlainWord)
        start = tokens.count
      }
    }
    tagger.classify(tokens[start...], isPlainWord: isPlainWord)
    return tokens
  }
}
