import Foundation
import NaturalLanguage

// English averaged perceptron, using NLTK's averaged_perceptron_tagger_eng weights.
// NLTag is only a vocabulary here. No system tagging or language assets are used.
struct PerceptronTagger: Sendable {
  static let shared = Result { try PerceptronTagger() }
  private let dictionary: [String: String]
  private let weights: PerceptronWeights

  private init() throws {
    guard let words = Bundle.module.url(forResource: "tagdict", withExtension: "json", subdirectory: "Resources/POS"),
          let model = Bundle.module.url(forResource: "weights", withExtension: "bin", subdirectory: "Resources/POS") else {
      throw CocoaError(.fileNoSuchFile)
    }
    dictionary = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: words))
    weights = try PerceptronWeights(url: model)
  }

  private func predict(_ word: String, _ context: [String], _ i: Int, _ prev: String, _ prev2: String) -> String {
    if let known = dictionary[word] { return known }
    let features = [
      "bias", "i suffix \(word.suffix(3))", "i pref1 \(word.prefix(1))",
      "i-1 tag \(prev)", "i-2 tag \(prev2)", "i tag+i-2 tag \(prev) \(prev2)",
      "i word \(context[i])", "i-1 tag+i word \(prev) \(context[i])",
      "i-1 word \(context[i-1])", "i-1 suffix \(context[i-1].suffix(3))",
      "i-2 word \(context[i-2])", "i+1 word \(context[i+1])",
      "i+1 suffix \(context[i+1].suffix(3))", "i+2 word \(context[i+2])"
    ]
    return weights.predict(features)
  }

  private func lexicalClass(_ tag: String) -> NLTag {
    switch tag {
    case "NNP", "NNPS": return .personalName
    case "NN", "NNS": return .noun
    case "DT", "PDT", "WDT": return .determiner
    case "PRP", "PRP$", "WP", "WP$", "EX": return .pronoun
    case "JJ", "JJR", "JJS": return .adjective
    case "RB", "RBR", "RBS", "WRB": return .adverb
    case "VB", "VBD", "VBG", "VBN", "VBP", "VBZ", "MD": return .verb
    case "IN", "TO": return .preposition
    case "CC": return .conjunction
    case "RP", "POS": return .particle
    case "CD": return .number
    case "UH": return .interjection
    default: return .otherWord
    }
  }

  /// - Parameter isPlainWord: whether a word in capitals is an ordinary word, and not another one such as "US" or "IT".
  func classify(_ tokens: ArraySlice<MToken>, isPlainWord: (String) -> Bool) {
    guard !tokens.isEmpty else { return }
    let words = tokens.map { token -> String in
      let word = token.text
      if word.contains("-") && !word.hasPrefix("-") { return "!HYPHEN" }
      if word.count == 4 && word.allSatisfy(\.isNumber) { return "!YEAR" }
      if token.tag == .number { return "!DIGITS" }
      return word.lowercased()
    }
    // Such capitals are a part of a name: "AT&T".
    func isJoinedToSymbol(_ i: Int) -> Bool {
      let next = tokens.startIndex + i + 1
      return next < tokens.endIndex && tokens[next - 1].whitespace.isEmpty && Lexicon.symbolSet[tokens[next].text] != nil
    }
    let context = ["-START-", "-START2-"] + words + ["-END-", "-END2-"]
    var prev = "-START-", prev2 = "-START2-"
    for (i, token) in tokens.enumerated() {
      var tag = predict(token.text, context, i + 2, prev, prev2)
      // Capitals alone make a word look like a name ("WHAT ARE YOU"). Ask about its usual spelling, and
      // believe the answer only for word classes that acronyms do not have.
      if tag.hasPrefix("NNP"), token.text.count > 1, token.text.allSatisfy(\.isUppercase), isPlainWord(token.text),
         !isJoinedToSymbol(i) {
        let usual = predict(token.text.lowercased(), context, i + 2, prev, prev2)
        if !["NN", "JJ", "FW", "CD"].contains(where: usual.hasPrefix) { tag = usual }
      }
      // A single capital at the end of a phrase is a label ("Plan A").
      // A determiner requires a following nominal.
      if tag == "DT", token.text.count == 1, token.text.first?.isUppercase == true,
         i + 1 == tokens.count || [".", ",", ";", ":", "!", "?"].contains(context[i + 3]) {
        tag = "NNP"
      }
      token.pennTag = tag
      if token.tag == nil { token.tag = lexicalClass(tag) }
      (prev2, prev) = (prev, tag)
    }
  }
}
