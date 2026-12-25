/// Decides which numbers a currency sign applies to, while `retokenize` walks over the tokens of a text.
///
/// A sign belongs to one amount ("$5, 10 people"), or to both ends of a range ("$5-10").
struct CurrencyScope {
  static let dashes: Set<String> = ["-", "‐", "‑", "–", "—"]

  private let tokens: [MToken]
  private var sign: String?
  private var isRange = false  // the sign waits for the second end of a range

  init(tokens: [MToken]) {
    self.tokens = tokens
  }

  /// Whether a sign still waits for an amount.
  var isOpen: Bool { sign != nil }

  mutating func open(_ sign: String) {
    self.sign = sign
    isRange = false
  }

  /// Outside a range a dash is a pause, except for the minus of "$-5" and "$ -5".
  mutating func passDash(_ dash: MToken, at i: Int) {
    guard Self.dashes.contains(dash.text), !isRange, !isNegativeSign(at: i), !isSuffixedRange(at: i) else { return }
    if dash.text != "-" || !dash.whitespace.isEmpty || !isAmount(at: i + 1) { sign = nil }
  }

  /// A sign without an amount does not cross a pause: "The symbol is $. 10 people came."
  mutating func passPunctuation(_ text: String) {
    if !Self.dashes.contains(text), text.contains(where: EnglishG2P.nonQuotePunctuations.contains) { sign = nil }
  }

  /// Returns the sign if `part` of the token at `i` completes an amount.
  mutating func take(for part: MToken, at i: Int, isAmountEnd: Bool) -> String? {
    guard Self.isNumeric(part) || isAmount(at: i) else {
      sign = nil
      return nil
    }
    guard isAmountEnd, i + 1 == tokens.count || !Self.isNumeric(tokens[i + 1]) else { return nil }
    let taken = sign
    // A spaced em dash separates phrases: "It costs $5 — 10 people came."
    isRange = isAmount(at: i + 2)
      && Self.dashes.contains(tokens[i + 1].text) && (tokens[i + 1].text != "—" || part.whitespace.isEmpty)
    if !isRange { sign = nil }
    return taken
  }

  /// The part of a token that takes the currency: "k" in "$100k", but "20" in "$20'll".
  static func amountEnd(of parts: [MToken]) -> Int {
    let last = parts.count - 1
    let isContraction = last >= 2 && EnglishG2P.isApostrophe(parts[last - 1].text) && parts[last].text.allSatisfy(\.isLetter)
    return isContraction ? last - 2 : last
  }

  /// Whether the token at `i` is the minus of an amount: "-$5", "$-5" or "$–5". In "$5-$10" it is a range.
  func isNegativeSign(at i: Int) -> Bool {
    let dash = tokens[i]
    guard ["-", "\u{2212}", "–"].contains(dash.text), dash.whitespace.isEmpty, i + 1 < tokens.count else { return false }
    if i > 0, tokens[i - 1].whitespace.isEmpty {
      if isSign(tokens[i - 1]) { return isAmount(at: i + 1) && !isSuffixedRange(at: i) }
      guard "([{\"“‘".contains(tokens[i - 1].text) else { return false }
    }
    let next = tokens[i + 1]
    guard dash.text != "–" else { return false }
    if isSign(next) { return next.whitespace.isEmpty && isAmount(at: i + 2) }
    // The system tagger keeps "$.50" in one token.
    return next.text.first.map { Lexicon.currencies[String($0)] != nil } == true && next.text.contains(where: \.isNumber)
  }

  /// Whether the dash at `i` separates amounts with the sign after the first one: "10€-20€". In "2026 $-5" it is a minus.
  private func isSuffixedRange(at i: Int) -> Bool {
    i > 1 && ["-", "–"].contains(tokens[i].text) && isSign(tokens[i - 1]) && isAmount(at: i - 2) && isAmount(at: i + 1)
      && tokens[(i - 2)...i].allSatisfy(\.whitespace.isEmpty)
  }

  private func isSign(_ token: MToken) -> Bool { Lexicon.currencies[token.text] != nil }

  /// Next to a sign, "100k" and "5m" are amounts too. The system tagger often labels them as other words.
  private func isAmount(at i: Int) -> Bool {
    i < tokens.count && (Self.isNumeric(tokens[i]) || tokens[i].text.first?.isNumber == true)
  }

  // The system tagger labels "4.99", "1,250" and "1'000" as other words, so check the text as well.
  private static func isNumeric(_ token: MToken) -> Bool {
    if token.tag == .number { return true }
    return token.text.contains(where: \.isNumber)
      && token.text.allSatisfy { $0.isNumber || $0 == "," || $0 == "." || EnglishG2P.isApostrophe(String($0)) }
  }
}
