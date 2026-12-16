import Foundation
import Testing
import NaturalLanguage
@testable import MisakiKit

@Test func offlineEnglishPronouncesArticlesInContext() throws {
  for british in [false, true] {
    let g2p = try EnglishG2P(british: british, tagger: .bundled)
    for text in ["Yet if you should forget me for a while",
                 "A vestige of the thoughts that once I had,",
                 "It was snowing again. Gentle six-pointed flakes from a picture book, settling on her jacket sleeve.",
                 "Plan A.", "Rossetti wrote a poem.", "The price is $100."] {
      let (phones, tokens) = g2p.phonemize(text: text)
      if text == "Plan A." {
        #expect(tokens.first { $0.text == "A" }?.phonemes == "ˈA")
      } else if text.contains("$") {
        #expect(phones.contains("dˈ"))
      } else {
        #expect(tokens.first { $0.text.lowercased() == "a" }?.phonemes == "ɐ")
      }
    }
  }
}

@Test func offlineTokenizerPreservesTextAndSpans() throws {
  let model = try BundledTokenizer()
  let text = "“Rossetti’s café” ☃️ — six-pointed,  $1,234.50.\nA vestige."
  let tokens = model.tokenize(text)
  #expect(tokens.map { $0.text + $0.whitespace }.joined() == text)
  for token in tokens {
    #expect(String(text[token.tokenRange]) == token.text)
  }
  #expect(tokens.first { $0.text == "1,234.50" }?.tag == .number)
  #expect(tokens.first { $0.text == "A" }?.tag == .determiner)
}

@Test func offlineProseCorpus() throws {
  let url = try #require(Bundle.module.url(forResource: "prose", withExtension: "tsv", subdirectory: "Fixtures"))
  let lines = try String(contentsOf: url, encoding: .utf8).split(separator: "\n")
  let offline = try EnglishG2P(tagger: .bundled)
  let reference = EnglishG2P(british: false)
  var matched = 0, total = 0, differingSplits = 0, articles = 0
  for line in lines {
    let text = String(line.split(separator: "\t")[2])
    let (_, actual) = offline.phonemize(text: text)
    let (_, expected) = reference.phonemize(text: text)
    #expect(!actual.isEmpty)
    for token in actual where token.text.lowercased() == "a" {
      articles += 1
      #expect(token.phonemes == "ɐ", "Article in \(text)")
    }
    if actual.map(\.text) != expected.map(\.text) { differingSplits += 1; continue }
    for (a, b) in zip(actual, expected) {
      total += 1
      if a.phonemes == b.phonemes { matched += 1 }
    }
  }
  print("POS: prose=\(lines.count) articles=\(articles) segmentation differences=\(differingSplits) matching phones=\(matched)/\(total)")
  #expect(articles > 100)
}

@Test func offlineVerbForms() throws {
  for british in [false, true] {
    let model = try EnglishG2P(british: british, tagger: .bundled)
    let present = british ? "ɹˈiːd" : "ɹˈid"
    for (sentence, tag, phones) in [
      ("I have read it.", "VBN", "ɹˈɛd"),
      ("I will read it.", "VB", present),
      ("I read books every day.", "VBP", present)
    ] {
      let token = try #require(model.phonemize(text: sentence).1.first { $0.text == "read" })
      #expect(token.pennTag == tag)
      #expect(token.phonemes == phones)
      #expect(MToken(copying: token).pennTag == tag)
    }
  }
}

@Test func offlineCompoundPronunciation() throws {
  for british in [false, true] {
    let model = try EnglishG2P(british: british, tagger: .bundled)
    let sentence = "Mr. Jones visited the U.S. at 10 a.m. and left at 5 p.m. in 20°C."
    let (phones, tokens) = model.phonemize(text: sentence)
    for word in ["Mr.", "U.S.", "a.m.", "p.m.", "20°C"] {
      let token = try #require(tokens.first { $0.text == word })
      #expect(String(sentence[token.tokenRange]) == word)
      #expect(token.phonemes?.isEmpty == false)
    }
    #expect(phones.contains("ˌAˈɛm"))
    #expect(phones.contains("ɡɹˈi"))
    #expect(phones.contains("sˈɛls"))
    #expect(!phones.contains("❓"))
  }
}

@Test func offlineDictionaryTenseAndFallback() {
  for british in [false, true] {
    let lexicon = Lexicon(british: british)
    func phones(_ word: String, _ tag: String) -> String? {
      let token = MToken(text: word, tokenRange: word.startIndex..<word.endIndex, tag: .verb, whitespace: "")
      token.pennTag = tag
      return lexicon.transcribe(token, ctx: TokenContext()).0
    }
    for word in ["read", "reread", "wound"] {
      #expect(phones(word, "VBP") == phones(word, "VB"))
      #expect(phones(word, "VBD") == phones(word, "VBN"))
      #expect(phones(word, "VBP") != phones(word, "VBD"))
    }
    #expect(phones("record", "VB")?.contains("kˈ") == true)
  }
}

@Test func offlineSpokenSymbolsAndTitles() throws {
  for british in [false, true] {
    let model = try EnglishG2P(british: british, tagger: .bundled)
    for (text, expansion) in [
      ("50%", "percent"), ("A & B", "and"), ("2+3", "plus"), ("@ home", "at"),
      ("Prof. Smith", "professor"), ("Smith Jr.", "junior"), ("Smith Sr.", "senior"),
      ("St. John", "saint"), ("Visit St. John", "saint"), ("Main St.", "street"),
      ("I live on Main St. The house is blue.", "street"),
      ("We left Main St. It was late.", "street"),
      ("12 Main St. John lives here.", "street")
    ] {
      let phones = model.phonemize(text: text).0
      let expected = model.phonemize(text: expansion).0
      #expect(!phones.contains("❓"))
      #expect(phones.contains(expected), "\(text) → \(phones), expected \(expected)")
    }
  }
}

@Test func offlineSignedNumbersAndRanges() throws {
  let tokenizer = try BundledTokenizer()
  let text = "-5 -5°C (-1.5°F) 5-10 A-5 six-pointed — 7"
  let tokens = tokenizer.tokenize(text)
  #expect(tokens.filter { $0.tag == .number }.map(\.text) == ["-5", "-5°C", "-1.5°F", "5", "10", "5", "six", "7"])
  #expect(tokens.filter { $0.tag == .dash }.count == 4)
  for token in tokens { #expect(String(text[token.tokenRange]) == token.text) }
  for british in [false, true] {
    let model = try EnglishG2P(british: british, tagger: .bundled)
    for value in ["5", "1.5", "4.99", "5°C", "1°F"] {
      let positive = model.phonemize(text: value).0
      let negative = model.phonemize(text: "-" + value).0
      #expect(!positive.isEmpty)
      #expect(negative.contains("mˈInəs"))
      #expect(negative.hasSuffix(positive))
      #expect(!negative.contains("❓"))
    }
  }
}

@Test func offlineNumberBoundaries() throws {
  let tokenizer = try BundledTokenizer()
  let fractions = tokenizer.tokenize("Use .5. Then -.5.")
  #expect(fractions.map(\.text) == ["Use", ".5", ".", "Then", "-.5", "."])
  #expect(fractions.filter { $0.tag == .punctuation }.map(\.text) == [".", "."])
  let text = "1,2,3 1,234,567.89 1234,567 1,2345 .5 -.5 1,000°C -1,234.5°F .5°C 1.2.3"
  let tokens = tokenizer.tokenize(text)
  #expect(tokens.map(\.text) == [
    "1", ",", "2", ",", "3", "1,234,567.89", "1234", ",", "567", "1", ",", "2345",
    ".5", "-.5", "1,000°C", "-1,234.5°F", ".5°C", "1.2.3"
  ])
  for token in tokens { #expect(String(text[token.tokenRange]) == token.text) }

  for british in [false, true] {
    let model = try EnglishG2P(british: british, tagger: .bundled)
    func phones(_ text: String) -> String { model.phonemize(text: text).0 }
    #expect(phones("1,2,3") == [phones("1"), phones("2"), phones("3")].joined(separator: ","))
    #expect(phones(".5").contains("pYnt"))
    #expect(phones(".5").hasSuffix(phones("5")))
    #expect(phones("-.5") == phones("minus") + " " + phones(".5"))
    for (temperature, number, unit) in [
      ("1,000°C", "1,000", "Celsius"), ("-1,234.5°F", "-1,234.5", "Fahrenheit"), (".5°C", ".5", "Celsius")
    ] {
      let result = phones(temperature)
      #expect(result.hasPrefix(phones(number) + " "))
      #expect(result.contains("ɡɹˈi"))
      #expect(result.hasSuffix(phones(unit)))
      #expect(!result.contains("❓"))
    }
  }
}

@Test func offlineAdjacentTemperatures() throws {
  for british in [false, true] {
    let model = try EnglishG2P(british: british, tagger: .bundled)
    let text = "20°C+5°C"
    let (phones, tokens) = model.phonemize(text: text)
    #expect(tokens.map(\.text) == ["20°C", "+", "5°C"])
    #expect(phones == ["20°C", "+", "5°C"].map { model.phonemize(text: $0).0 }.joined())
    #expect(!phones.contains("❓"))
    for token in tokens { #expect(String(text[token.tokenRange]) == token.text) }
  }
}

@Test func offlineAbbreviationBoundaries() throws {
  for british in [false, true] {
    let model = try EnglishG2P(british: british, tagger: .bundled)
    for (left, right) in [
      ("I live in the U.S.", "The weather is nice."),
      ("We left at 5 p.m.", "It was dark."),
      ("We met Smith Jr.", "He was nice."),
      ("We met Smith Sr.", "He was nice."),
      ("I live on Main St.", "The house is blue.")
    ] {
      let (first, _) = model.phonemize(text: left)
      let (second, tail) = model.phonemize(text: right)
      let (both, tokens) = model.phonemize(text: left + " " + right)
      #expect(first.hasSuffix("."))
      #expect(both == first + " " + second)
      #expect(tokens.suffix(tail.count).map(\.pennTag) == tail.map(\.pennTag))
    }
    for text in ["Mr. Jones", "St. John", "U.S. Army", "5 p.m. today", "a.m. and p.m. hours"] {
      #expect(!model.phonemize(text: text).0.contains("."))
    }
  }
}

@Test func explicitSystemTaggerMatchesDefault() throws {
  let original = EnglishG2P(british: true, unk: "?")
  let explicit = try EnglishG2P(british: true, tagger: .system, unk: "?")
  let text = "The car is here."
  #expect(original.phonemize(text: text).0 == explicit.phonemize(text: text).0)
}

@Test func structuredTokensSurviveCopyAndSingleSpanMerge() throws {
  let model = try EnglishG2P(tagger: .bundled)
  let tokens = try BundledTokenizer().tokenize("-1.5°C U.S.")
  #expect(tokens.first?.kind == .temperature(value: "-1.5", unit: .celsius))
  #expect(tokens.last?.kind == .abbreviation)
  for token in tokens {
    let copy = MToken(copying: token)
    let merged = model.mergeTokens([token])
    #expect(copy.kind == token.kind)
    #expect(merged.kind == token.kind)
    #expect(merged.endsSentence == token.endsSentence)
  }
  #expect(model.mergeTokens(tokens).kind == .plain)
}
