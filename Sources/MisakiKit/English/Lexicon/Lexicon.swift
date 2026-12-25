import Foundation
import NaturalLanguage

final class Lexicon {
  static let lexiconOrdinals: [Int] = [39, 45] + Array(65...90) + Array(97...122)
  static let ordinals: Set<String> = Set(["st", "nd", "rd", "th"])

  static let primaryStress: Character = "ˈ"
  static let secondaryStress: Character = "ˌ"
  static let vowelSet: Set<Character> = Set("AIOQWYaiuæɑɒɔəɛɜɪʊʌᵻ")
  static let symbolSet: [String: String] = ["%": "percent", "&": "and", "+": "plus", "@": "at"]
  static let usTaus: Set<Character> = Set("AIOWYiuæɑəɛɪɹʊʌ")
  static let currencies: [String: (String, String)] = [
      "$": ("dollar", "cent"),
      "£": ("pound", "pence"),
      "€": ("euro", "cent")
  ]
  
  private let british: Bool
  private let capStresses: (Double, Double) = (0.5, 2.0)
  private let num2Words = EnglishNum2Word()

  private let golds: [String: Pronunciation]
  private let silvers: [String: Pronunciation]
  /// Longer spans cannot match a dictionary key, even with an inflected ending such as "'s" or "ing".
  let longestWord: Int

  private let recognizesNumericTokens: Bool

  init(british: Bool, recognizesNumericTokens: Bool = false) {
    self.recognizesNumericTokens = recognizesNumericTokens
    self.british = british
    let dictionary = PronunciationDictionary.shared(british: british)
    golds = dictionary.golds
    silvers = dictionary.silvers
    longestWord = dictionary.longestKey + 4
  }

  /// Applies stress modifications to phonetic strings
  static func applyStress(_ phoneticString: String?, stress: Double?) -> String? {
    func restress(_ ps: String) -> String {
      let characters = Array(ps)
      var indexedChars: [(Double, Character)] = characters.enumerated().map { (Double($0), $1) }
      
      // Find stress positions and their corresponding vowel positions
      var stressToVowel: [Int: Int] = [:]
      for (i, char) in characters.enumerated() {
        if stresses.contains(char) {
          // Find next vowel after this stress marker
          for j in (i + 1)..<characters.count {
            if Lexicon.vowelSet.contains(characters[j]) {
              stressToVowel[i] = j
              break
            }
          }
        }
      }
      
      // Reposition stress markers
      for (stressIndex, vowelIndex) in stressToVowel {
        let stressChar = indexedChars[stressIndex].1
        indexedChars[stressIndex] = (Double(vowelIndex) - 0.5, stressChar)
      }
      
      // Sort by position and extract characters
      return String(indexedChars.sorted { $0.0 < $1.0 }.map { $0.1 })
    }
    
    guard let phoneticString else { return nil }
    guard let stress else { return phoneticString }
    
    let stresses = Set<Character>([Lexicon.primaryStress, Lexicon.secondaryStress])
          
    if stress < -1 {
      return phoneticString.replacingOccurrences(of: String(Lexicon.primaryStress), with: "")
                           .replacingOccurrences(of: String(Lexicon.secondaryStress), with: "")
    } else if stress == -1 || (stress == 0 || stress == -0.5) && phoneticString.contains(Lexicon.primaryStress) {
      return phoneticString.replacingOccurrences(of: String(Lexicon.secondaryStress), with: "")
                            .replacingOccurrences(of: String(Lexicon.primaryStress), with: String(Lexicon.secondaryStress))
    } else if (stress == 0 || stress == 0.5 || stress == 1) && !phoneticString.contains(where: { stresses.contains($0) }) {
      if !phoneticString.contains(where: { Lexicon.vowelSet.contains($0) }) {
        return phoneticString
      }
      return restress(String(Lexicon.secondaryStress) + phoneticString)
    } else if stress >= 1 && !phoneticString.contains(Lexicon.primaryStress) && phoneticString.contains(Lexicon.secondaryStress) {
      return phoneticString.replacingOccurrences(of: String(Lexicon.secondaryStress), with: String(Lexicon.primaryStress))
    } else if stress > 1 && !phoneticString.contains(where: { stresses.contains($0) }) {
      if !phoneticString.contains(where: { Lexicon.vowelSet.contains($0) }) {
        return phoneticString
      }
      return restress(String(Lexicon.primaryStress) + phoneticString)
    }
    
    return phoneticString
  }
  
  func transcribe(_ token: MToken, ctx: TokenContext) -> (String?, Int?) {
    var word = token.text
    if let alias = token.`_`.alias { word = alias }
    word = word.replacingOccurrences(of: String(UnicodeScalar(8216)!), with: "'")
               .replacingOccurrences(of: String(UnicodeScalar(8217)!), with: "'")
    word = word.precomposedStringWithCompatibilityMapping
    word = Self.commaGrouped(word)
    
    word = String(word.map { unicodeNumericIfNeeded($0) } )
    
    let stress: Double? = (word == word.lowercased() ? nil : (word == word.uppercased() ? capStresses.1 : capStresses.0))
    switch token.kind {
    case let .time(hour, minute, meridiem):
      func number(_ value: Int) -> String? {
        getNumber(String(value), currency: nil, is_head: true, num_flags: token.`_`.num_flags).0
      }
      guard let hours = number(hour) else { return (nil, nil) }
      var parts = [hours]
      if minute > 0 {
        if minute < 10 {
          guard let oh = lookup("oh", tag: nil, stress: nil, ctx: nil).0 else { return (nil, nil) }
          parts.append(oh)
        }
        guard let minutes = number(minute) else { return (nil, nil) }
        parts.append(minutes)
      }
      if let meridiem {
        guard let letters = getNNP(meridiem).phoneme else { return (nil, nil) }
        parts.append(letters)
      }
      return (Lexicon.applyStress(parts.joined(separator: " "), stress: token.`_`.stress), 4)
    case let .temperature(rawValue, unit):
      let value = Self.commaGrouped(String(rawValue.precomposedStringWithCompatibilityMapping.map(unicodeNumericIfNeeded)))
      if let number = getNumber(value, currency: nil, is_head: true, num_flags: "").0,
         let degree = golds["degree"]?.plain, let scale = golds[unit.rawValue]?.plain {
        return ([number, degree + (Double(value)?.magnitude == 1 ? "" : "z"), scale].joined(separator: " "), 4)
      }
    case .abbreviation where word.filter({ $0 == "." }).count > 1:
      return getNNP(word)
    default: break
    }
    let res = getWord(word, pennTag: token.pennTag, tag: token.tag, stress: stress, ctx: ctx)
    if let phoneme = res.phoneme {
      return (Lexicon.applyStress(appendCurrency(phoneme, currency: token.`_`.currency), stress: token.`_`.stress), res.rating)
    } else if isNumber(word: word, is_head: token.`_`.is_head) {
      let num = getNumber(word, currency: token.`_`.currency, is_head: token.`_`.is_head, num_flags: token.`_`.num_flags)
      return (Lexicon.applyStress(num.0, stress: token.`_`.stress), num.1)
    } else if !word.unicodeScalars.allSatisfy({ Lexicon.lexiconOrdinals.contains(Int($0.value)) }) {
      return (nil, nil)
    }
    
    return (nil, nil)
  }
  
  /// Digits grouped by apostrophes: "1'000".
  static let apostropheGroups = #"\d{1,3}(?:['\u2018\u2019]\d{3})+(?!\d)"#

  /// Writes a number grouped by apostrophes with commas: "1'000th" becomes "1,000th". An ending keeps its own apostrophe.
  private static func commaGrouped(_ word: String) -> String {
    // Most words are not numbers, so check that before running the expression.
    guard let first = word.first, first.isNumber || first == "-", word.contains(where: { "'\u{2018}\u{2019}".contains($0) }),
          let number = word.range(of: "^-?" + apostropheGroups, options: .regularExpression) else { return word }
    return String(word[number].map { $0.isNumber || $0 == "-" ? $0 : "," }) + word[number.upperBound...]
  }

  /// Converts Unicode digits to ASCII digits if needed
  private func unicodeNumericIfNeeded(_ c: Character) -> Character {
    guard c.isNumber else { return c }
    
    if let numericValue = c.wholeNumberValue {
      if numericValue >= 0 && numericValue <= 9 {
        return Character("\(numericValue)")
      }
    }
    
    return c
  }
    
  private func getWord(_ word: String, pennTag: String?, tag: NLTag?, stress: Double?, ctx: TokenContext) -> (phoneme: String?, rating: Int?) {
    // Offline numeric tokens such as -1.5 must bypass dotted-initial handling.
    if !recognizesNumericTokens || tag != .number {
      let sc = getSpecialCase(word, tag: tag, stress: stress, ctx: ctx)
      if sc.phoneme != nil { return sc }
    }
    var candidate = word
    let wl = word.lowercased()
    
    if word.count > 1,
       word.replacingOccurrences(of: "'", with: "").allSatisfy({ $0.isLetter }),
       word != word.lowercased(),
       (!(tag?.isProperNoun ?? false) || word.count > 7),
       golds[word] == nil, silvers[word] == nil,
       (word == word.uppercased() || word.dropFirst().lowercased() == word.dropFirst()),
        (golds[wl] != nil || silvers[wl] != nil || [stem_s, stem_ed, stem_ing].contains(where: { fn in fn(wl, tag, stress, ctx).0 != nil })) {
      candidate = wl
    }
    
    if isKnown(candidate) {
      return lookup(candidate, pennTag: pennTag, tag: tag, stress: stress, ctx: ctx)
    } else if candidate.hasSuffix("s'"), isKnown(String(candidate.dropLast(2)) + "'s") {
      return lookup(String(candidate.dropLast(2)) + "'s", tag: tag, stress: stress, ctx: ctx)
    } else if candidate.hasSuffix("'"), isKnown(String(candidate.dropLast())) {
      return lookup(String(candidate.dropLast()), tag: tag, stress: stress, ctx: ctx)
    }
    
    let s = stem_s(candidate, tag: tag, stress: stress, ctx: ctx)
    if s.phoneme != nil { return s }
    
    let ed = stem_ed(candidate, tag: tag, stress: stress, ctx: ctx)
    if ed.phoneme != nil { return ed }
    
    let ing = stem_ing(candidate, tag: tag, stress: (stress == nil ? 0.5 : stress), ctx: ctx)
    if ing.phoneme != nil { return ing }
    
    return contraction(candidate, pennTag: pennTag, tag: tag, stress: stress)
  }

  /// Contractions missing from the dictionary, such as "who're" and "I'd've": a known word and a spoken ending.
  private func contraction(_ word: String, pennTag: String?, tag: NLTag?, stress: Double?) -> (phoneme: String?, rating: Int?) {
    let lower = word.lowercased()
    guard let suffix = ["n't", "'re", "'ve", "'ll", "'d", "'m"].first(where: { lower.hasSuffix($0) }), word.count > suffix.count else {
      return (nil, nil)
    }
    let base = word.dropLast(suffix.count)
    // The ending follows the word, so the word itself never ends the phrase.
    let stem = getWord(String(base), pennTag: pennTag, tag: tag, stress: stress, ctx: TokenContext(endsPhrase: false))
    guard let phonemes = stem.phoneme,
          let ending = ending(String(word.suffix(suffix.count)), of: base, tag: tag, after: phonemes) else { return (nil, nil) }
    return (phonemes + ending, stem.rating)
  }
  
  private func getSpecialCase(_ word: String, tag: NLTag?, stress: Double?, ctx: TokenContext) -> (phoneme: String?, rating: Int?) {
    if let sym = Lexicon.symbolSet[word] {
      return lookup(sym, tag: nil, stress: nil, ctx: ctx)
    } else if word.trimmingCharacters(in: CharacterSet(charactersIn: ".")).contains("."),
              word.allSatisfy({ $0.isLetter || $0 == "." }) {
      let parts = word.split(separator: ".")
      if parts.map({ $0.count }).max() ?? 0 < 3 {
        return getNNP(word)
      }
    } else if word == "a" || word == "A" {
      if tag == .determiner { return ("ɐ", 4) }
      return ("ˈA", 4)
    } else if ["am", "Am", "AM"].contains(word) {
      if let t = tag, pennTag(for: t, token: word).hasPrefix("NN") {
        return getNNP(word)
      }
      
      if ctx.futureVowel == nil || word != "am" || (stress != nil && stress! > 0) {
        if let v = golds["am"]?.plain { return (v, 4) }
      }
      return ("ɐm", 4)
    } else if ["an", "An", "AN"].contains(word) {
      if word == "AN", let t = tag, pennTag(for: t, token: word).hasPrefix("NN") {
        return getNNP(word)
      }
      return ("ɐn", 4)
    } else if word == "I", let tag, isPersonalPrononun(tag: tag, token: word) {
      return (String(Lexicon.secondaryStress) + "I", 4)
    } else if ["by", "By", "BY"].contains(word), getParentTag(tag, token: word) == "ADV" {
      return ("bˈI", 4)
    } else if ["to", "To"].contains(word) || (word == "TO" && tag == .preposition) {
      let chosen: String
      if ctx.futureVowel == nil {
        chosen = (golds["to"]?.plain) ?? "to"
      } else if ctx.futureVowel == false {
        chosen = "tə"
      } else {
        chosen = "tʊ"
      }
      return (chosen, 4)
    } else if ["in", "In"].contains(word) || (word == "IN" && !(tag?.isProperNoun ?? false)) {
      let s = (ctx.futureVowel == nil || tag != .preposition) ? String(Lexicon.primaryStress) : ""
      return (s + "ɪn", 4)
    } else if ["the", "The"].contains(word) || (word == "THE" && tag == .determiner) {
      return (ctx.futureVowel == true ? "ði" : "ðə", 4)
    } else if tag == .preposition, word.range(of: "(?i)vs\\.?$", options: .regularExpression) != nil {
      return lookup("versus", tag: nil, stress: nil, ctx: ctx)
    } else if ["used", "Used", "USED"].contains(word) {
      if case .forms(let forms)? = golds["used"] {
        if (tag == .verb || tag == .adjective) && ctx.futureTo, let past = forms["VBD"] ?? nil { return (past, 4) }
        if let phonemes = forms["DEFAULT"] ?? nil { return (phonemes, 4) }
      }
    }
    
    return (nil, nil)
  }
    
  private func lookup(_ w: String, pennTag: String? = nil, tag: NLTag?, stress: Double?, ctx: TokenContext?) -> (phoneme: String?, rating: Int?) {
    var word = w
    var isNNP: Bool? = nil
    if word == word.uppercased(), golds[word] == nil {
      word = word.lowercased()
      isNNP = tag?.isProperNoun
    }
    var entry = golds[word]
    var rating = 4
    if entry == nil, isNNP != true {
      entry = silvers[word]
      rating = 3
    }
    
    let phoneticString: String?
    switch entry {
    case .plain(let phonemes)?:
      phoneticString = phonemes
    case .forms(let forms)?:
      // Nothing follows in the phrase: function words such as "will" take their stressed form.
      if let ctx, ctx.endsPhrase, let final = forms["None"] {
        phoneticString = final
      } else if let pennTag, let value = forms[pennTag] {
        phoneticString = value
      } else {
        phoneticString = forms[getParentTag(tag, token: w) ?? "DEFAULT"] ?? forms["DEFAULT"] ?? nil
      }
    case nil:
      phoneticString = nil
    }
    
    if phoneticString == nil || (isNNP == true && !(phoneticString ?? "").contains(Lexicon.primaryStress)) {
      let nn = getNNP(word)
      if nn.phoneme != nil { return nn }
    }
    
    let applied = Lexicon.applyStress(phoneticString, stress: stress)
    return (applied, rating)
  }
  
  private func getParentTag(_ tag: NLTag?, token: String?) -> String? {
    guard let tag = tag else { return "XX" }
    let pennTag = pennTag(for: tag, token: token)
    if pennTag.hasPrefix("VB") { return "VERB" }
    if pennTag.hasPrefix("NN") { return "NOUN" }
    if pennTag.hasPrefix("ADV") || pennTag.hasPrefix("RB") { return "ADV" }
    if pennTag.hasPrefix("ADJ") || pennTag.hasPrefix("JJ") { return "ADJ" }
    return "XX"
  }
  
  /// Spells out acronyms, abbreviations and proper nouns letter-by-letter
  private func getNNP(_ word: String) -> (phoneme: String?, rating: Int?) {
    // Punctuation is silent, but digits and letters without a name make the word unknown.
    let pieces: [String?] = word.filter { $0.isLetter || $0.isNumber }.map { ch in
      if ch.isLetter {
        let s = String(ch).uppercased()
        if let v = golds[s]?.plain { return v }
      }
      return nil
    }
    
    if pieces.contains(where: { $0 == nil }) { return (nil, nil) }
    
    let joined = Lexicon.applyStress(pieces.compactMap{ $0 }.joined(separator: ""), stress: 0)
    if let joined {
      let ps = joined.replacingLastOccurrence(of: Lexicon.secondaryStress, with: Lexicon.primaryStress)
      return (ps, 3)
    }
  
    return (nil, nil)
  }
  
  var minus: String? { lookup("minus", tag: nil, stress: nil, ctx: nil).phoneme }

  /// Whether the dictionary has an entry for `word` as a prefix, such as "non-".
  func isPrefix(_ word: String) -> Bool {
    golds[word.lowercased() + "-"] != nil
  }

  private func isKnown(_ word: String) -> Bool {
    if golds[word] != nil || Lexicon.symbolSet[word] != nil || silvers[word] != nil { return true }
    
    if !word.allSatisfy({ ch in
      if let v = ch.unicodeScalars.first?.value {
        return Lexicon.lexiconOrdinals.contains(Int(v))
      }
      return false
    }) {
      return false
    }
    
    if word.count == 1 { return true }
    if word == word.uppercased(), golds[word.lowercased()] != nil { return true }
    let idx = word.index(after: word.startIndex)
    return word[idx...].uppercased() == word[idx...]
  }
  
  private func stem_s(_ word: String, tag: NLTag?, stress: Double?, ctx: TokenContext?) -> (phoneme: String?, rating: Int?) {
    guard word.count >= 3, word.hasSuffix("s") else { return (nil, nil) }
    var stem: String?
    
    if !word.hasSuffix("ss"), isKnown(String(word.dropLast())) {
      stem = String(word.dropLast())
    } else if (word.hasSuffix("'s") || (word.count > 4 && word.hasSuffix("es") && !word.hasSuffix("ies"))), isKnown(String(word.dropLast(2))) {
      stem = String(word.dropLast(2))
    } else if word.count > 4 && word.hasSuffix("ies"), isKnown(String(word.dropLast(3)) + "y") {
      stem = String(word.dropLast(3)) + "y"
    }
    
    guard let s = stem else { return (nil, nil) }
    let looked = lookup(s, tag: tag, stress: stress, ctx: ctx)
    return (pluralizeS(looked.0), looked.1)
  }
  
  private func pluralizeS(_ stem: String?) -> String? {
    guard let stem = stem, !stem.isEmpty else { return nil }
    if let last = stem.last, "ptkfθ".contains(last) { return stem + "s" }
    if let last = stem.last, "szʃʒʧʤ".contains(last) { return stem + (british ? "ɪ" : "ᵻ") + "z" }
    return stem + "z"
  }
  
  private func pastEd(_ stem: String?) -> String? {
    guard let stem = stem, !stem.isEmpty else { return nil }
    if let last = stem.last, "pkfθʃsʧ".contains(last) { return stem + "t" }
    if stem.hasSuffix("d") { return stem + (british ? "ɪ" : "ᵻ") + "d" }
    if !stem.hasSuffix("t") { return stem + "d" }
    if british || stem.count < 2 { return stem + "ɪd" }
    if let penult = stem.dropLast().last, Lexicon.usTaus.contains(penult) { return String(stem.dropLast()) + "ɾᵻd" }
    return stem + "ᵻd"
  }

  private func stem_ed(_ word: String, tag: NLTag?, stress: Double?, ctx: TokenContext?) -> (phoneme: String?, rating: Int?) {
    guard word.count >= 4, word.hasSuffix("d") else { return (nil, nil) }
    var stem: String?
    
    if !word.hasSuffix("dd"), isKnown(String(word.dropLast())) {
      stem = String(word.dropLast())
    } else if word.count > 4 && word.hasSuffix("ed") && !word.hasSuffix("eed"), isKnown(String(word.dropLast(2))) {
      stem = String(word.dropLast(2))
    }
    
    guard let s = stem else { return (nil, nil) }
    let looked = lookup(s, tag: tag, stress: stress, ctx: ctx)
    return (pastEd(looked.0), looked.1)
  }
  
  private func progIng(_ stem: String?) -> String? {
    guard let stem = stem, !stem.isEmpty else { return nil }
    
    if british {
      if let last = stem.last, "əː".contains(last) { return nil }
    } else {
      if stem.count > 1, stem.hasSuffix("t"), let penult = stem.dropLast().last, Lexicon.usTaus.contains(penult) {
        return String(stem.dropLast()) + "ɾɪŋ"
      }
    }
    
    return stem + "ɪŋ"
  }

  private func stem_ing(_ word: String, tag: NLTag?, stress: Double?, ctx: TokenContext?) -> (phoneme: String?, rating: Int?) {
    guard word.count >= 5, word.hasSuffix("ing") else { return (nil, nil) }
    var stem: String?
    
    if word.count > 5, isKnown(String(word.dropLast(3))) {
      stem = String(word.dropLast(3))
    } else if isKnown(String(word.dropLast(3)) + "e") {
      stem = String(word.dropLast(3)) + "e"
    } else if word.count > 5, word.range(of: #"([bcdgklmnprstvxz])\1ing$|cking$"#, options: .regularExpression) != nil, isKnown(String(word.dropLast(4))) {
      stem = String(word.dropLast(4))
    }
    
    guard let s = stem else { return (nil, nil) }
    let looked = lookup(s, tag: tag, stress: stress, ctx: ctx)
    return (progIng(looked.phoneme), looked.rating)
  }
  
  /// Phonemes of an inflected or contracted ending of `word`, which sounds like `stem`.
  /// `tag` is the word class of `word`, or of the whole contraction.
  func ending(_ text: String, of word: Substring, tag: NLTag?, after stem: String) -> String? {
    // A capital is a letter of its own ("3D", "vitaminD") unless the whole word is in capitals ("WALKED").
    let isCapitalized = word.filter(\.isLetter).count > 1 && word == word.uppercased()
    guard text == text.lowercased() || (isCapitalized && text == text.uppercased()) else { return nil }
    guard let last = stem.last(where: { $0 != "ː" }) else { return nil }
    let afterVowel = Lexicon.vowelSet.contains(last)
    let text = text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'").replacingOccurrences(of: "\u{2018}", with: "'")
    let inflected: String?
    switch text {
    case "s", "'s", "es", "s'": inflected = pluralizeS(stem)
    case "d", "ed": inflected = pastEd(stem)
    case "ing": inflected = progIng(stem) ?? stem + "ɪŋ"
    case "n't": return "ᵊnt"
    case "'d":
      if "td".contains(last) { return "əd" }  // "it'd"
      guard "pkfθʃsʧbɡvðzʒʤ".contains(last) else { return "d" }  // "where'd", "turn'd"
      // An old past tense ("look'd") joins the verb, but "would" and "had" keep their vowel ("Jack'd", "this'd").
      guard tag == .verb || tag == .adjective else { return "əd" }
      return "pkfθʃsʧ".contains(last) ? "t" : "d"
    case "'ve": return afterVowel ? "v" : "əv"
    case "'ll": return afterVowel ? "l" : "əl"
    case "'re": return british ? "ə" : "əɹ"
    case "'m": return "m"
    default: return nil
    }
    // The rules may flap a final "t", but never change the length of the stem. The marked sounds stay as given.
    return inflected.map { String($0.dropFirst(stem.count)) }
  }

  private func isCurrency(_ word: String) -> Bool {
    if !word.contains(".") { return true }
    if word.filter({ $0 == "." }).count > 1 { return false }
    if let cents = word.split(separator: ".").last { return cents.count < 3 || Set(cents) == Set(["0"]) }
    
    return false
  }
  
  private func appendCurrency(_ phoneme: String?, currency: String?) -> String? {
    guard let phoneme, let currency else { return phoneme }
    
    if let pair = Lexicon.currencies[currency] {
      if let plural = stem_s(pair.0 + "s", tag: nil, stress: nil, ctx: nil).phoneme {
        return phoneme + " " + plural
      }
    }
    
    return phoneme
  }
  
  private func isNumber(word: String, is_head: Bool) -> Bool {
    if word.allSatisfy({ !$0.isNumber }) { return false }    
    let suffixes: [String] = ["ing", "'d", "ed", "'s"] + Lexicon.ordinals + ["s"]
    var core = word
    for s in suffixes {
      if core.hasSuffix(s) {
        core = String(core.dropLast(s.count))
        break
      }
    }
    
    return core.enumerated().allSatisfy { (i, c) in
        return c.isNumber || c == "," || c == "." || (is_head && i == 0 && c == "-")
    }
  }
    
  /// Helper function to check if a string contains only digits
  private func isPlainDigits(_ string: String) -> Bool {
    return !string.isEmpty && string.allSatisfy { $0.isNumber }
  }
  
  private func getNumber(_ input: String, currency: String?, is_head: Bool, num_flags: String) -> (String?, Int?) {
    var result: [(String, Int)] = []

    func appendLookup(_ w: String, s: Double?) {
      let looked = lookup(w, tag: nil, stress: s, ctx: nil)
      if let p = looked.0, let r = looked.1 { result.append((p, r)) }
    }
    
    func extend_num(_ num: String, first: Bool = true, escape: Bool = false) {
      let splits: [String]
      if escape {
        splits = num.split(whereSeparator: { !$0.isLetter }).map(String.init)
      } else {
        if let val = Decimal(string: num) {
          splits = num2Words.convert(val).split(whereSeparator: { !$0.isLetter }).map(String.init)
        } else {
          splits = num.split(whereSeparator: { !$0.isLetter }).map(String.init)
        }
      }
      
      for (i, w) in splits.enumerated() {
        if w != "and" || num_flags.contains("&") {
          if first && i == 0 && splits.count > 1 && w == "one" && num_flags.contains("a") {
            result.append(("ə", 4))
          } else {
            let s = (w == "point") ? -2.0 : nil
            appendLookup(w, s: s)
          }
        } else if w == "and" && num_flags.contains("n") && !result.isEmpty {
          let last = result.removeLast()
          result.append((last.0 + "ən", last.1))
        }
      }
    }
    
    var word = input
    var suffix: String? = nil
    if let m = word.range(of: "[a-z']+$", options: .regularExpression) {
      suffix = String(word[m])
      word.removeSubrange(m)
    }
        
    if word.hasPrefix("-") {
      appendLookup("minus", s: nil)
      word.removeFirst()
    }
    
    // Thousands groups mark a quantity, even after a letter or a sign ("CHF1,000", "+1,000").
    let is_head = is_head || word.contains(",") && word.wholeMatch(of: #/\d{1,3}(?:,\d{3})+(?:\.\d+)?/#) != nil

    // Int cannot hold more than 18 digits safely, and nobody reads such numbers as words.
    if word.split(whereSeparator: { !$0.isNumber && $0 != "," }).contains(where: { $0.count(where: \.isNumber) > 18 }) {
      var digits = word
      var ordinal: Decimal?
      if let suffix, Lexicon.ordinals.contains(suffix), let last = digits.last?.wholeNumberValue {
        ordinal = Decimal(last)
        digits.removeLast()
      }
      for character in digits {
        if character == "." { appendLookup("point", s: -2) } else if character.isNumber { extend_num(String(character), first: false) }
      }
      if let ordinal { extend_num(num2Words.convert(ordinal, to: .ordinal), first: false, escape: true) }
      if let currency, let units = Lexicon.currencies[currency],
         let plural = stem_s(units.0 + "s", tag: nil, stress: nil, ctx: nil).phoneme {
        result.append((plural, 4))
      }
    } else if isPlainDigits(word), let sf = suffix, Lexicon.ordinals.contains(sf) {
      if let n = Int(word) {
        extend_num(num2Words.convert(Decimal(n), to: .ordinal), escape: true)
      }
    } else if result.isEmpty, word.count == 4, !Lexicon.currencies.contains(where: { currency == $0.key }), isPlainDigits(word) {
      if let n = Int(word) {
        extend_num(num2Words.convert(Decimal(n), to: .year), escape: true)
      }
    } else if !is_head && !word.contains(".") {
      let num = word.replacingOccurrences(of: ",", with: "")
      if num.first == "0" || num.count > 3 {
        for n in num { extend_num(String(n), first: false) }
      } else if num.count == 3 && !num.hasSuffix("00") {
        extend_num(String(num.first!))
        if num[num.index(num.startIndex, offsetBy: 1)] == "0" {
          result.append(lookup("O", tag: nil, stress: -2, ctx: nil) as! (String, Int))
          extend_num(String(num.last!), first: false)
        } else {
          extend_num(String(num.suffix(2)), first: false)
        }
      } else {
        extend_num(num)
      }
    } else if word.filter({ $0 == "." }).count > 1 || !is_head {
      var first = true
      for num in word.replacingOccurrences(of: ",", with: "").split(separator: ".").map(String.init) {
        if num.isEmpty {}
        else if num.first == "0" || (num.count != 2 && num.dropFirst().contains(where: { $0 != "0" })) {
          for n in num {
            extend_num(String(n), first: false)
          }
        } else {
          extend_num(num, first: first)
        }
        first = false
      }
    } else if let curr = currency, let units = Lexicon.currencies[curr], isCurrency(word) {
          var pairs: [(Int, String)] = []
          let parts = word.replacingOccurrences(of: ",", with: "").split(separator: ".", omittingEmptySubsequences: false)
          let a = parts.indices.contains(0) ? Int(parts[0]) ?? 0 : 0
          let b = parts.indices.contains(1) ? Int(parts[1].count == 1 ? parts[1] + "0" : parts[1]) ?? 0 : 0
          pairs = [(a, units.0), (b, units.1)].filter { _ in true }
          if pairs.count > 1 {
              if pairs[1].0 == 0 { pairs = Array(pairs.prefix(1)) }
              else if pairs[0].0 == 0 { pairs = Array(pairs.suffix(1)) }
          }
      
          for (i, (num, unit)) in pairs.enumerated() {
              if i > 0 { appendLookup("and", s: nil) }
              extend_num(String(num), first: i == 0)
              if abs(num) != 1 && unit != "pence" {
                  if let s = stem_s(unit + "s", tag: nil, stress: nil, ctx: nil).0 { result.append((s, 4)) }
              } else {
                  appendLookup(unit, s: nil)
              }
          }
      } else {
        if isPlainDigits(word) {
          if let n = Int(word) { word = num2Words.convert(Decimal(n), to: .decimal) }
        } else if !word.contains(".") {
            let num = word.replacingOccurrences(of: ",", with: "")
          if let n = Int(num) {
            word = num2Words.convert(Decimal(n),
                                     to: (suffix != nil && Lexicon.ordinals.contains(suffix!)) ? .ordinal : .decimal)
          }
        } else {
            let num = word.replacingOccurrences(of: ",", with: "")
            if num.first == "." {
                let tail = num.dropFirst().compactMap { Int(String($0)) }.map { num2Words.convert(Decimal($0)) }.joined(separator: " ")
                word = "point " + tail
            } else {
              if let d = Decimal(string: num, locale: Locale(identifier: "en_US_POSIX")) { word = num2Words.convert(d) }
            }
        }
        
        extend_num(word, escape: true)
    }
  
    if result.isEmpty { return (nil, nil) }
    
    var text = result.map { $0.0 }.joined(separator: " ")
    let rating = result.map { $0.1 }.min() ?? 4
    
    if let s = suffix, s == "s" || s == "'s" {
      text = pluralizeS(text) ?? text
    } else if let s = suffix, s == "ed" || s == "'d" {
      text = pastEd(text) ?? text
    } else if suffix == "ing" {
      text = progIng(text) ?? text
    }
    
    return (text, rating)
  }
}
