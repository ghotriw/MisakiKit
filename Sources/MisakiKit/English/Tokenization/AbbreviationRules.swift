enum AbbreviationRules {
  private static let sentenceStarters: Set<String> = [
    "A", "An", "The", "I", "We", "You", "He", "She", "It", "They", "This", "That",
    "There", "Here", "Then", "But", "And", "My", "Our", "His", "Her", "Their"
  ]

  /// Whether the next word opens a sentence or a quotation. There "No." is an answer, not "number".
  /// The very start of the text does not count: it is as likely to be a title such as "No. 5".
  static func startsStatement(after tokens: [MToken]) -> Bool {
    guard let last = tokens.last else { return false }
    if "“‘".contains(last.text) || ("\"'".contains(last.text) && last.whitespace.isEmpty) { return true }
    guard let previous = tokens.last(where: { !"\"'“”‘’()[]—–-".contains($0.text) }) else { return false }
    return previous.endsSentence || ".!?…:".contains(previous.text)
  }

  static func apply(to token: MToken, preceding: ArraySlice<MToken>, following: Substring) {
    // The dot belongs to the token, so look past closing quotes and brackets for the end of the sentence.
    let after = following.drop(while: { "\"'”’)]".contains($0) }).drop(while: { $0.isWhitespace })
    let rest = following.drop(while: { $0.isWhitespace })
    let next = rest.prefix(while: { $0.isLetter })
    switch token.text {
    case "Prof.": token.`_`.alias = "professor"
    case "Sr.": token.`_`.alias = "senior"
    case "Jr.": token.`_`.alias = "junior"
    case "St.":
      // A capital after a street name can start a new sentence ("Main St. The ...").
      let afterName = preceding.last?.text.first?.isUppercase == true
      let afterNumber = preceding.dropLast().last?.tag == .number
      let street = next.first?.isUppercase != true ||
        (afterName && (afterNumber || Self.sentenceStarters.contains(String(next))))
      token.`_`.alias = street ? "street" : "saint"
    case "approx.", "Approx.": token.`_`.alias = "approximately"
    case "No.": token.`_`.alias = "number"  // the tokenizer accepts it only before a digit
    case "e.g.", "E.g.", "i.e.", "I.e.", "vs.", "Vs.":
      if token.text.lowercased() == "vs." { token.`_`.alias = "versus" }
      token.endsSentence = after.isEmpty  // otherwise it introduces what follows
      return
    default: break
    }
    let word = token.text.lowercased()
    if word == "etc." {
      token.endsSentence = after.first.map { $0.isUppercase || $0.isNumber || "\"'“‘".contains($0) } ?? true
      return
    }
    if word == "approx." {
      token.endsSentence = after.isEmpty || Self.sentenceStarters.contains(String(after.prefix(while: { $0.isLetter })))
      return
    }
    let isSuffix = token.text == "Jr." || token.text == "Sr." || token.`_`.alias == "street"
    if isSuffix || token.text.dropLast().contains(".") {
      // Preserve the original token span. The final dot can also mark a pause.
      let gap = following[..<rest.startIndex]
      let newLine = next.first?.isUppercase == true && gap.contains(where: \.isNewline)
      token.endsSentence = rest.isEmpty || newLine ||
        (!gap.isEmpty && Self.sentenceStarters.contains(String(next)))
    }
  }
}
