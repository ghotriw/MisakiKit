protocol EnglishTokenizer {
  var recognizesNumericTokens: Bool { get }
  func tokenize(_ text: String) -> [MToken]
}
