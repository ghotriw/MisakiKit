import Foundation
import NaturalLanguage

/// Main G2P pipeline for English text.
///
/// An instance is not thread-safe: use it from one thread at a time, or create one per thread.
/// Instances of the same dialect share their dictionaries, so additional ones are cheap.
final public class EnglishG2P {
  private let british: Bool
  public enum Tagger: Sendable {
    case system
    case bundled
  }

  private let tokenizer: any EnglishTokenizer
  private let lexicon: Lexicon
  private let fallback: G2PFallback?
  private let unk: String
    
  static let punctuationTags: Set<NLTag> =  Set([.openQuote, .closeQuote, .openParenthesis, .closeParenthesis, .punctuation, .sentenceTerminator, .otherPunctuation])
  static let punctuactions: Set<Character> = Set(";:,.!?—…\"“”")
  
  // spaCy-style punctuation tags https://github.com/explosion/spaCy/blob/master/spacy/glossary.py
  static let punctuationTagPhonemes: [String: String] = [
      "``": String(UnicodeScalar(8220)!),     // Left double quotation mark
      "\"\"": String(UnicodeScalar(8221)!),   // Right double quotation mark
      "''": String(UnicodeScalar(8221)!)      // Right double quotation mark
  ]
  
  static let nonQuotePunctuations: Set<Character> = Set(punctuactions.filter { !"\"\u{201C}\u{201D}".contains($0) })
  static let vowels: Set<Character> = Set("AIOQWYaiuæɑɒɔəɛɜɪʊʌᵻ")
  static let consonants: Set<Character> = Set("bdfhjklmnpstvwzðŋɡɹɾʃʒʤʧθ")
  static let subTokenJunks: Set<Character> = Set("',-._\u{2018}\u{2019}/")
  static let stresses = "ˌˈ"
  static let primaryStress = stresses[stresses.index(stresses.startIndex, offsetBy: 1)]
  static let secondaryStress = stresses[stresses.index(stresses.startIndex, offsetBy: 0)]
  // Splits words into subtokens such as acronym boundaries, signs, commas, decimals, multiple quotes, camelCase boundaries and so forth.
  // An apostrophe joins one final letter (don't). Longer endings stay separate (we + ' + ll) and are looked up together first.
  // Curly quotes are written as ICU escapes because editors tend to replace them with straight ones.
  static let subtokenizeRegexPattern = #"^['\u2018\u2019]+|\p{Lu}(?=\p{Lu}\p{Ll})|(?:^-)?\d{1,3}(?:['\u2018\u2019]\d{3})+(?!\d)(?:\.\d+)?|(?:^-)?(?:\d?[,.]?\d)+|[-_]+|['\u2018\u2019]{2,}|\p{L}*?(?:['\u2018\u2019]\p{L})*?\p{Ll}(?=\p{Lu})|\p{L}+(?:['\u2018\u2019]\p{L}(?![\p{L}'\u2018\u2019]))?|[^-_\p{L}'\u2018\u2019\d]|['\u2018\u2019]"#
  static let subtokenizeRegex = try! NSRegularExpression(pattern: EnglishG2P.subtokenizeRegexPattern, options: [])
  // Matches the pattern of form [link text](url) and captures the two parts
  private static let linkRegex = try! NSRegularExpression(pattern: #"\[([^\]]+)\]\(([^\)]*)\)"#, options: [])
  
  struct PreprocessFeature {
    enum Value {
      case int(Int)
      case double(Double)
      case string(String)
    }
    
    let value: Value
    let tokenRange: Range<String.Index>
  }

  /// - Parameter fallback: pronounces words unknown to the lexicon; `nil` (default) leaves them as `unk`,
  ///   like Python misaki with `fallback=None`.
  public convenience init(british: Bool = false, unk: String = "❓", fallback: G2PFallback? = nil) {
    self.init(british: british, tokenizer: SystemTokenizer(), unk: unk, fallback: fallback)
  }

  /// Choose the tagging engine independently of the pronunciation dialect.
  /// - Throws: Only for `.bundled`, if the English model cannot be loaded.
  public convenience init(british: Bool = false, tagger: Tagger, unk: String = "❓",
                          fallback: G2PFallback? = nil) throws {
    let tokenizer: any EnglishTokenizer
    switch tagger {
    case .system: tokenizer = SystemTokenizer()
    case .bundled: tokenizer = try BundledTokenizer(british: british)
    }
    self.init(british: british, tokenizer: tokenizer, unk: unk, fallback: fallback)
  }

  private init(british: Bool, tokenizer: any EnglishTokenizer, unk: String, fallback: G2PFallback?) {
    self.british = british
    self.tokenizer = tokenizer
    self.lexicon = Lexicon(british: british, recognizesNumericTokens: tokenizer.recognizesNumericTokens)
    self.fallback = fallback
    self.unk = unk
  }

  private func tokenContext(_ ctx: TokenContext, ps: String?, token: MToken) -> TokenContext {
    var vowel = ctx.futureVowel
    // An unknown word (nil) still continues the phrase.
    var endsPhrase = ps == nil ? false : ctx.endsPhrase
    var isSpoken = false
    
    if let ps = ps {
      for c in ps {
        if EnglishG2P.nonQuotePunctuations.contains(c) {
          vowel = nil
          if !isSpoken { endsPhrase = true }
          break
        }
        // Some sounds, such as the "ɐ" of the article, are in neither set below.
        if c.isLetter, !EnglishG2P.stresses.contains(c) {
          isSpoken = true
          endsPhrase = false
        }
        
        if EnglishG2P.vowels.contains(c) {
          vowel = true
          break
        }
        
        if EnglishG2P.consonants.contains(c) {
          vowel = false
          break
        }
      }
    }
    let futureTo = (token.text == "to" || token.text == "To") || (token.text == "TO" && (token.tag == .particle || token.tag == .preposition))
    return TokenContext(futureVowel: vowel, futureTo: futureTo, endsPhrase: endsPhrase)
  }
  
  func stressWeight(_ phonemes: String?) -> Int {
    let dipthongs = Set("AIOQWYʤʧ")
    guard let phonemes else { return 0 }
    return phonemes.reduce(0) { sum, character in
      sum + (dipthongs.contains(character) ? 2 : 1)
    }
  }
  
  private func resolveTokens(_ tokens: inout [MToken]) {
    let text = tokens.dropLast().map { $0.text + $0.whitespace }.joined() + (tokens.last?.text ?? "")
    let prespace = text.contains(" ") || text.contains("/") || Set(text.compactMap { c -> Int? in
      if EnglishG2P.subTokenJunks.contains(c) { return nil }
      
      if c.isLetter { return 0 }
      if c.isNumber { return 1 }
      return 2
    }).count > 1
        
    for i in 0..<tokens.count {
      if tokens[i].phonemes == nil {
        if i == tokens.count - 1, let last = tokens[i].text.last, EnglishG2P.nonQuotePunctuations.contains(last) {
          tokens[i].phonemes = tokens[i].text
          tokens[i].`_`.rating = 3
        } else if tokens[i].text.allSatisfy({ EnglishG2P.subTokenJunks.contains($0) }) {
          tokens[i].phonemes = ""
          tokens[i].`_`.rating = 3
        }
      } else if i > 0 {
          tokens[i].`_`.prespace = prespace
      }
    }
    
    guard !prespace else { return }
    
    var indices: [(Bool, Int, Int)] = []
    for (i, tk) in tokens.enumerated() {
      if let ps = tk.phonemes, !ps.isEmpty {
        indices.append((ps.contains(Lexicon.primaryStress), stressWeight(ps), i))
      }
    }
    if indices.count == 2, tokens[0].text.uppercased() == "O", tokens.count > 2, Self.isApostrophe(tokens[1].text) {
      // Irish names stress the part after O'.
      tokens[0].phonemes = Lexicon.applyStress(tokens[0].phonemes, stress: -0.5)
      return
    }
    if indices.count == 2, tokens[indices[0].2].text.count == 1 {
        let i = indices[1].2
      tokens[i].phonemes = Lexicon.applyStress(tokens[i].phonemes, stress: -0.5)
        return
    } else if indices.count < 2 || indices.map({ $0.0 ? 1 : 0 }).reduce(0, +) <= (indices.count + 1) / 2 {
        return
    }
    indices.sort { ($0.0 ? 1 : 0, $0.1) < ($1.0 ? 1 : 0, $1.1) }
    let cut = indices.prefix(indices.count / 2)

    for x in cut {
      let i = x.2
      tokens[i].phonemes = Lexicon.applyStress(tokens[i].phonemes, stress: -0.5)
    }
  }
    
  /// Text without markup, the pronunciation features found in it and the way back to the original text.
  typealias PreprocessTuple = (text: String, features: [PreprocessFeature], source: SourceMap)
    
  /// Preprocesses the string in case there are some parts where the pronounciation or stress is pre-dictated using Markdown-like link format, e.g.
  /// "[Misaki](/misˈɑki/) is a G2P engine designed for [Kokoro](/kˈOkəɹO/) models."
  private func preprocess(text: String) -> PreprocessTuple {
    var result = ""
    var source = SourceMap(source: text)
    var features: [(value: PreprocessFeature.Value, start: Int, end: Int)] = []

    func copy(_ range: Range<String.Index>) {
      guard !range.isEmpty else { return }
      source.append(clean: result.utf8.count, from: range.lowerBound)
      result += text[range]
    }

    // Unlike `Character.isWhitespace`, this set includes the zero-width space.
    let scalars = text.unicodeScalars, blank = CharacterSet.whitespacesAndNewlines
    let start = scalars.firstIndex { !blank.contains($0) } ?? text.endIndex
    let end = scalars.lastIndex { !blank.contains($0) }.map { scalars.index(after: $0) } ?? text.endIndex
    var lastEnd = start

    Self.linkRegex.enumerateMatches(in: text, options: [], range: NSRange(start..<end, in: text)) { match, _, _ in
      // NSRange counts UTF-16 units, so convert it instead of offsetting by characters.
      guard let match,
            let link = Range(match.range, in: text),
            let grapheme = Range(match.range(at: 1), in: text),
            let phoneme = Range(match.range(at: 2), in: text).map({ String(text[$0]) }) else { return }

      copy(lastEnd..<link.lowerBound)
      let featureStart = result.utf8.count
      copy(grapheme)
      lastEnd = link.upperBound

      let value: PreprocessFeature.Value
      if let intValue = Int(phoneme) {
        value = .int(intValue)
      } else if ["0.5", "+0.5"].contains(phoneme) {
        value = .double(0.5)
      } else if phoneme == "-0.5" {
        value = .double(-0.5)
      } else if phoneme.count > 1, let first = phoneme.first, first == phoneme.last, first == "/" || first == "#" {
        value = .string(String(phoneme.dropLast()))
      } else {
        return
      }
      features.append((value, featureStart, result.utf8.count))
    }
    copy(lastEnd..<end)

    // Indices are valid only in the finished string.
    var cursor = (offset: 0, index: result.startIndex)
    func index(_ offset: Int) -> String.Index {
      cursor.index = result.utf8.index(cursor.index, offsetBy: offset - cursor.offset)
      cursor.offset = offset
      return cursor.index
    }
    return (result, features.map { PreprocessFeature(value: $0.value, tokenRange: index($0.start)..<index($0.end)) }, source)
  }
    
  private func tokenize(preprocessedText: PreprocessTuple) -> [MToken] {
    let text = preprocessedText.text
    var tokens = tokenizer.tokenize(text)
    var next = 0

    // Features and tokens are both in text order.
    for feature in preprocessedText.features {
      let range = feature.tokenRange
      while next < tokens.count, tokens[next].tokenRange.upperBound <= range.lowerBound { next += 1 }

      if case .string(let string) = feature.value, string.hasPrefix("/") {
        // A pronunciation replaces exactly the marked text, so split tokens that cross its borders ("Misaki" + "'s").
        for border in [range.lowerBound, range.upperBound] {
          if let i = tokens[next...].firstIndex(where: { $0.tokenRange.upperBound > border }),
             tokens[i].tokenRange.lowerBound < border {
            let (head, tail) = split(tokens[i], at: border, in: text)
            tokens.replaceSubrange(i...i, with: head + tail)
            if border == range.lowerBound { next = i + head.count }
          }
        }
        // The first token speaks for the whole phrase. The others are silent and join it later.
        var isFirst = true
        for token in tokens[next...].prefix(while: { $0.tokenRange.upperBound <= range.upperBound }) {
          token.`_`.is_head = isFirst
          token.phonemes = isFirst ? String(string.dropFirst()) : ""
          token.`_`.rating = 5
          isFirst = false
        }
        // An ending right after the markup follows the marked sounds: "[walk](/wˈɔk/)ed" ends in "t".
        if let ending = tokens[next...].first(where: { $0.tokenRange.lowerBound >= range.upperBound }),
           ending.tokenRange.lowerBound == range.upperBound,
           let phonemes = lexicon.ending(ending.text, of: text[range], tag: tokens[next].tag, after: String(string.dropFirst())) {
          ending.phonemes = phonemes
          ending.`_`.rating = 4
        }
        continue
      }

      for token in tokens[next...].prefix(while: { $0.tokenRange.lowerBound < range.upperBound })
      where token.tokenRange.contains(range) || range.contains(token.tokenRange) {
        switch feature.value {
        case .int(let int): token.`_`.stress = Double(int)
        case .double(let double): token.`_`.stress = double
        case .string(let string): token.`_`.num_flags = String(string.dropFirst())
        }
      }
    }

    return tokens
  }

  /// Splits a token that markup covers only in part. Separators at the cut become tokens of their own.
  private func split(_ token: MToken, at border: String.Index, in text: String) -> (head: [MToken], tail: [MToken]) {
    func isSeparator(_ c: Character) -> Bool {
      !c.isLetter && !c.isNumber && !"'\u{2018}\u{2019}".contains(c)
        && Lexicon.currencies[String(c)] == nil && Lexicon.symbolSet[String(c)] == nil
    }
    func piece(_ range: Range<String.Index>, separator: Bool) -> MToken {
      let part = MToken(copying: token)
      part.text = String(text[range])
      part.tokenRange = range
      part.whitespace = ""
      part.kind = .plain
      part.endsSentence = false
      part.`_`.alias = nil  // the alias describes the whole token
      part.isRemainder = !separator
      if separator {
        part.tag = .punctuation
        part.pennTag = nil
        // The colon of a clock time is silent.
        if case .time = token.kind { part.phonemes = " " }
      }
      return part
    }
    func pieces(_ range: Range<String.Index>) -> [MToken] {
      let slice = text[range]
      guard let first = slice.firstIndex(where: { !isSeparator($0) }),
            let last = slice.lastIndex(where: { !isSeparator($0) }) else { return [piece(range, separator: true)] }
      var lower = first
      // Keep the point of a fraction (".5").
      if lower > range.lowerBound, text[lower].isNumber, text[text.index(before: lower)] == "." { lower = text.index(before: lower) }
      let upper = text.index(after: last)
      return [(range.lowerBound..<lower, true), (lower..<upper, false), (upper..<range.upperBound, true)]
        .filter { !$0.0.isEmpty }.map { piece($0.0, separator: $0.1) }
    }

    let head = pieces(token.tokenRange.lowerBound..<border)
    let tail = pieces(border..<token.tokenRange.upperBound)
    // The dot of an abbreviation ("[Dr](/dˈɑktəɹ/). Smith") is a pause only at the end of a sentence.
    if tail.count == 1, tail[0].text == ".", text[token.tokenRange].contains(where: \.isLetter),
       token.tokenRange.upperBound < text.endIndex {
      tail[0].phonemes = ""
    }
    tail.last?.whitespace = token.whitespace
    tail.last?.endsSentence = token.endsSentence
    return (head, tail)
  }
  
  func mergeTokens(_ tokens: [MToken], unk: String? = nil) -> MToken {
    let stressSet = Set(tokens.compactMap { $0._.stress })
    let currencySet = Set(tokens.compactMap { $0._.currency })
    let ratings: Set<Int?> = Set(tokens.map { $0._.rating })
        
    var phonemes: String? = nil
    if let unk {
      var phonemeBuilder = ""
      for token in tokens {
        if token._.prespace,
           !phonemeBuilder.isEmpty,
           !(phonemeBuilder.last?.isWhitespace ?? false),
           token.phonemes?.isEmpty == false {
          phonemeBuilder += " "
        }
        phonemeBuilder += token.phonemes ?? unk
      }
      phonemes = phonemeBuilder
    }
    
    // Concatenate surface text and whitespace
    let mergedText = tokens.dropLast().map { $0.text + $0.whitespace }.joined() + (tokens.last?.text ?? "")

    // Choose tag from token with highest casing score
    func score(_ t: MToken) -> Int {
      return t.text.reduce(0) { $0 + (String($1) == String($1).lowercased() ? 1 : 2) }
    }
    let tagSource = tokens.max(by: { score($0) < score($1) })
    
    let tokenRangeStart = tokens.first!.tokenRange.lowerBound
    let tokenRangeEnd = tokens.last!.tokenRange.upperBound
    let flagChars = Set(tokens.flatMap { Array($0._.num_flags) })
    
    let merged = MToken(
      text: mergedText,
      tokenRange: Range<String.Index>(uncheckedBounds: (lower: tokenRangeStart, upper: tokenRangeEnd)),
      tag: tagSource?.tag,
      whitespace: tokens.last?.whitespace ?? "",
      phonemes: phonemes,
      start_ts: tokens.first?.start_ts,
      end_ts: tokens.last?.end_ts,
      underscore: Underscore(
        is_head: tokens.first?._.is_head ?? false,
        alias: nil,
        stress: (stressSet.count == 1 ? stressSet.first : nil),
        currency: currencySet.max(),
        num_flags: String(flagChars.sorted()),
        prespace: tokens.first?._.prespace ?? false,
        rating: ratings.contains(where: { $0 == nil }) ? nil : ratings.compactMap { $0 }.min()
      )
    )
    merged.pennTag = tagSource?.pennTag
    // Only an unchanged span still represents the same abbreviation or temperature.
    if tokens.count == 1 { merged.kind = tokens[0].kind }
    merged.endsSentence = tokens.last?.endsSentence ?? false
    return merged
  }
    
  func foldLeft(_ tokens: [MToken]) -> [MToken] {
    var result: [MToken] = []
    for token in tokens {
      if let last = result.last, !token.`_`.is_head {
        _ = result.popLast()
        let merged = mergeTokens([last, token], unk: unk)
        result.append(merged)
      } else {
        result.append(token)
      }
    }
    return result
  }
  
  func subtokenize(word: String) -> [Substring] {
    // Match the composed form, where "é" is one letter even if the text spells it as "e" + accent.
    // Composition keeps the number of characters, so they lead back to the original word.
    let composed = word.precomposedStringWithCanonicalMapping
    var end = composed.startIndex
    var wordEnd = word.startIndex

    // Some accented letters have no composed form. Never cut inside a character.
    func characterBorder(_ utf16Offset: Int) -> String.Index {
      var index = composed.utf16.index(composed.startIndex, offsetBy: utf16Offset)
      while index < composed.endIndex, String.Index(index, within: composed) == nil {
        index = composed.utf16.index(after: index)
      }
      return index
    }

    let range = NSRange(composed.startIndex..., in: composed)
    return EnglishG2P.subtokenizeRegex.matches(in: composed, options: [], range: range).compactMap { match in
      let lower = max(end, characterBorder(match.range.lowerBound))
      let upper = characterBorder(match.range.upperBound)
      guard lower < upper else { return nil }
      let wordLower = word.index(wordEnd, offsetBy: composed.distance(from: end, to: lower))
      wordEnd = word.index(wordLower, offsetBy: composed.distance(from: lower, to: upper))
      end = upper
      return word[wordLower..<wordEnd]
    }
  }

  /// A token, or the parts of a compound that are pronounced together.
  enum Word {
    case token(MToken)
    case compound([MToken])
  }

  // The system tagger labels "4.99", "1,250" and "1'000" as other words, so check the text as well.
  private static func isNumeric(_ token: MToken) -> Bool {
    if token.tag == .number { return true }
    return token.text.contains(where: \.isNumber) && token.text.allSatisfy { $0.isNumber || $0 == "," || $0 == "." || isApostrophe(String($0)) }
  }

  private static let dashes: Set<String> = ["-", "‐", "‑", "–", "—"]

  private static func isApostrophe(_ text: String) -> Bool {
    ["'", "\u{2018}", "\u{2019}"].contains(text)
  }

  private static func isAlphanumeric(_ character: Character?) -> Bool {
    character.map { $0.isLetter || $0.isNumber } ?? false
  }
  
  func retokenize(_ tokens: [MToken], in text: String) -> [Word] {
    var words: [Word] = []
    var currency: String? = nil
    var isRange = false  // `currency` waits for the second end of a range
    
    for (i, token) in tokens.enumerated() {
      let needsSplit = (token.`_`.alias == nil && token.phonemes == nil)
      var subtokens: [MToken] = []
      if needsSplit && token.kind == .plain {
        let word = token.text
        var cursor = (word: word.startIndex, text: token.tokenRange.lowerBound)
        subtokens = subtokenize(word: word).map { part in
          let t = MToken(copying: token)
          let lower = text.utf8.index(cursor.text, offsetBy: word.utf8.distance(from: cursor.word, to: part.startIndex))
          let upper = text.utf8.index(lower, offsetBy: part.utf8.count)
          cursor = (part.endIndex, upper)
          t.text = String(part)
          t.tokenRange = lower..<upper
          t.whitespace = ""
          t.`_`.is_head = true
          t.`_`.prespace = false
          return t
        }
      } else {
        subtokens = [token]
      }
      subtokens.last?.whitespace = token.whitespace
      // The sub-token that takes the currency: "k" in "$100k", but "20" in "$20'll".
      var amountEnd = subtokens.count - 1
      if amountEnd >= 2, Self.isApostrophe(subtokens[amountEnd - 1].text), subtokens[amountEnd].text.allSatisfy(\.isLetter) {
        amountEnd -= 2
      }
          
      for j in 0..<subtokens.count {
        let token = subtokens[j]

        // Outside a range a dash is a pause, except for the minus of "$-5".
        let followsSign = i > 0 && tokens[i - 1].whitespace.isEmpty && Lexicon.currencies[tokens[i - 1].text] != nil
        let isMinus = (token.text == "-" || (token.text == "–" && followsSign)) && token.whitespace.isEmpty && i + 1 < tokens.count && Self.isNumeric(tokens[i + 1])
        if Self.dashes.contains(token.text), !isRange, !isMinus { currency = nil }
      
        if token.`_`.alias != nil || token.phonemes != nil {
          // Do nothing at his point
        } else if Lexicon.currencies[token.text] != nil {
          currency = token.text
          isRange = false
          token.phonemes = ""
          token.`_`.rating = 4
        } else if token.text == "/", token.whitespace.isEmpty || j + 1 < subtokens.count,
                  Self.isAlphanumeric(j > 0 ? subtokens[j - 1].text.last
                                            : (i > 0 && tokens[i - 1].whitespace.isEmpty ? tokens[i - 1].text.last : nil)),
                  Self.isAlphanumeric(j + 1 < subtokens.count ? subtokens[j + 1].text.first
                                                              : (i + 1 < tokens.count ? tokens[i + 1].text.first : nil)) {
          // "and/or", "24/7": keep the words apart.
          token.phonemes = " "
          token.`_`.rating = 3
        } else if let tag = token.tag, tag == .dash || EnglishG2P.punctuationTags.contains(tag),
                  ["-", "‐", "‑"].contains(token.text),
                  i > 0, i + 1 < tokens.count,
                  tokens[i - 1].whitespace.isEmpty, token.whitespace.isEmpty,
                  tokens[i - 1].text.last?.isLetter == true,
                  let next = tokens[i + 1].text.first, next.isLetter || next.isNumber {
          // Prefixes such as "non-" and "re-" have entries of their own. Inside a compound the same letters
          // are another word ("coup-de-grace").
          let startsCompound = i < 2 || !tokens[i - 2].whitespace.isEmpty || !Self.dashes.contains(tokens[i - 2].text)
          if startsCompound, case .compound(let parts)? = words.last, parts.count == 1, lexicon.isPrefix(parts[0].text) {
            parts[0].`_`.alias = parts[0].text + "-"
          }
          // Keep the hyphen for alignment without interrupting pronunciation context.
          token.phonemes = " "
          token.`_`.rating = 3
        } else if token.tag == .dash || (token.tag == .punctuation && token.text == "–") {
          token.phonemes = "—"
          token.`_`.rating = 3
        } else if let tag = token.tag, EnglishG2P.punctuationTags.contains(tag), !token.text.lowercased().unicodeScalars.allSatisfy({ (97...122).contains(Int($0.value)) }) {
          if let val = EnglishG2P.punctuationTagPhonemes[token.text] {
            token.phonemes = val
          } else {
            token.phonemes = token.text.filter { EnglishG2P.punctuactions.contains($0) }
          }
          // A sign without an amount does not cross a pause: "The symbol is $. 10 people came."
          if !Self.dashes.contains(token.text), token.text.contains(where: EnglishG2P.nonQuotePunctuations.contains) { currency = nil }
          token.`_`.rating = 4
        } else if currency != nil {
          if !Self.isNumeric(token) {
            currency = nil
          } else if j == amountEnd && (i + 1 == tokens.count || !Self.isNumeric(tokens[i + 1])) {
            token.`_`.currency = currency
            // The sign belongs to one amount, or to both ends of a range such as "$5-10" or "$5 – 10".
            // A spaced em dash separates phrases: "It costs $5 — 10 people came."
            isRange = i + 2 < tokens.count && Self.isNumeric(tokens[i + 2])
              && Self.dashes.contains(tokens[i + 1].text) && (tokens[i + 1].text != "—" || token.whitespace.isEmpty)
            if !isRange { currency = nil }
          }
        } else if j > 0 && j < subtokens.count - 1 && token.text == "2" {
          let prev = subtokens[j - 1].text
          let next = subtokens[j + 1].text
          if (prev.last?.isLetter == true && next.first?.isLetter == true) ||
             (prev == "-" && next == "-") {
            token.`_`.alias = "to"
          }
        }
           
        if token.kind != .plain || token.`_`.alias != nil || token.phonemes != nil {
          words.append(.token(token))
        } else if case .compound(var parts)? = words.last, parts.last?.whitespace.isEmpty == true {
          words.removeLast()  // keeps `parts` uniquely referenced, so that appending does not copy it
          token.`_`.is_head = false
          parts.append(token)
          words.append(.compound(parts))
        } else {
          words.append(token.whitespace.isEmpty ? .compound([token]) : .token(token))
        }
      }
    }
                
    return words.map { word in
      if case .compound(let parts) = word, parts.count == 1 { return .token(parts[0]) }
      return word
    }
  }
   
  /// Turns the text into phonemes that can then be fed to text-to-speech (TTS) engine for converting to audio.
  /// - Parameter performPreprocess: whether to interpret `[word](/phonemes/)` markup.
  /// - Returns: the phoneme string and its tokens. Each `tokenRange` refers to `text` as passed in.
  public func phonemize(text: String, performPreprocess: Bool = true) -> (String, [MToken]) {
    let pre: PreprocessTuple
    if performPreprocess {
        pre = self.preprocess(text: text)
    } else {
        pre = (text: text, features: [], source: SourceMap(source: text))
    }

    var tokens = tokenize(preprocessedText: pre)
    tokens = foldLeft(tokens)
    
    let words = retokenize(tokens, in: pre.text)
    // From here on ranges refer to the original text, also for the fallback.
    pre.source.restoreRanges(of: words.flatMap { word in
      switch word {
      case .token(let token): [token]
      case .compound(let parts): parts
      }
    }, in: pre.text)
    
    var ctx = TokenContext()
    for i in stride(from: words.count - 1, through: 0, by: -1) {
      switch words[i] {
      case .token(let w):
        if w.endsSentence { ctx = TokenContext() }
        if w.phonemes == nil {
          let out = lexicon.transcribe(w, ctx: ctx)
          w.phonemes = out.0
          w.`_`.rating = out.1
        }
        
        if w.phonemes == nil, let out = fallback?.phonemes(for: w) {
          w.phonemes = out.phonemes
          w.`_`.rating = out.rating
        }
        if w.phonemes == nil, w.isRemainder { w.phonemes = "" }
        // "No.5" has no space of its own to separate the words.
        if w.text == "No.", w.`_`.alias == "number", w.whitespace.isEmpty, let phones = w.phonemes { w.phonemes = phones + " " }
        
        if w.endsSentence, let phones = w.phonemes, !phones.hasSuffix(".") {
          w.phonemes = phones + "."
        }
        if w.phonemes != " " {
          ctx = tokenContext(ctx, ps: w.phonemes, token: w)
        }
      case .compound(var arr):
        var left = 0
        var right = arr.count
        var fallbackResult: (phonemes: String, rating: Int)?
        var fallbackAsked = false  // ask once per compound, even if several sub-tokens stay unresolved
        // Skip spans that cannot match, so that hashes and other long unbroken strings take linear time:
        // those longer than any dictionary word, and those with a digit after a letter (no word or number has one).
        func firstCandidate(before right: Int) -> Int {
          var start = right - 1
          var length = arr[start].text.count
          var hasDigit = arr[start].text.contains(where: \.isNumber)
          while start > 0 {
            let previous = arr[start - 1].text
            length += previous.count
            if length > lexicon.longestWord || (hasDigit && previous.contains(where: \.isLetter)) { break }
            hasDigit = hasDigit || previous.contains(where: \.isNumber)
            start -= 1
          }
          return start
        }
        left = firstCandidate(before: right)
        while left < right {
          let hasFixed = arr[left..<right].contains { $0.`_`.alias != nil || $0.phonemes != nil }
          // "O'" of "O'Shea" is not the "o'" of "o'clock", so leave its apostrophe out of the lookup.
          let isCut = right - left == 2 && right < arr.count && arr[left].text.uppercased() == "O"
            && Self.isApostrophe(arr[left + 1].text)
          let token: MToken? = hasFixed || isCut ? nil : mergeTokens(Array(arr[left..<right]))
          let res: (String?, Int?) = (token == nil) ? (nil, nil) : lexicon.transcribe(token!, ctx: ctx)
          
          if let phonemes = res.0 {
            arr[left].phonemes = phonemes
            arr[left].`_`.rating = res.1
            for j in (left + 1)..<right {
              arr[j].phonemes = ""
              arr[j].`_`.rating = res.1
            }
            ctx = tokenContext(ctx, ps: phonemes, token: token!)
            right = left
            left = right > 0 ? firstCandidate(before: right) : 0
          } else if left + 1 < right {
            left += 1
          } else {
            right -= 1
            let last = arr[right]
            if last.phonemes == nil {
              if last.text.allSatisfy({ EnglishG2P.subTokenJunks.contains($0) }) {
                last.phonemes = ""
                last.`_`.rating = 3
              } else {
                // A fallback that declines (nil) must behave like no fallback: keep resolving the sub-tokens.
                if !fallbackAsked, let fallback {
                  fallbackAsked = true
                  if let out = fallback.phonemes(for: mergeTokens(arr)) {
                    fallbackResult = out
                    break
                  }
                }
                ctx.endsPhrase = false
              }
            }
            arr[right] = last
            left = right > 0 ? firstCandidate(before: right) : 0
          }
        }
        
        if let out = fallbackResult {
          ctx.endsPhrase = false
          let first = arr[0]
          first.phonemes = out.phonemes
          first.`_`.rating = out.rating
          arr[0] = first
          if arr.count > 1 {
            for j in 1..<arr.count {
              arr[j].phonemes = ""
              arr[j].`_`.rating = out.rating
            }
          }
        } else {
          resolveTokens(&arr)
        }
      }
    }
    
    let finalTokens: [MToken] = words.map { item in
      switch item {
      case .token(let token): return token
      case .compound(let parts): return mergeTokens(parts, unk: parts.allSatisfy(\.isRemainder) ? "" : unk)
      }
    }
        
    for i in 0..<finalTokens.count {
      if var ps = finalTokens[i].phonemes, !ps.isEmpty {
        ps = ps.replacingOccurrences(of: "ɾ", with: "T").replacingOccurrences(of: "ʔ", with: "t")
        finalTokens[i].phonemes = ps
      }
    }

    let result = finalTokens.map { ( $0.phonemes ?? self.unk ) + $0.whitespace }.joined()
    return (result, finalTokens)
  }
}
