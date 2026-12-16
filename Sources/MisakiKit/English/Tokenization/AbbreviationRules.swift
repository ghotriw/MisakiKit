enum AbbreviationRules {
  private static let sentenceStarters: Set<String> = [
    "A", "An", "The", "I", "We", "You", "He", "She", "It", "They", "This", "That",
    "There", "Here", "Then", "But", "And", "My", "Our", "His", "Her", "Their"
  ]

  static func apply(to token: MToken, preceding: ArraySlice<MToken>, following: Substring) {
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
    default: break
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
