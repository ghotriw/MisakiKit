import Testing
@testable import MisakiKit

/// Every number in a sentence must sound like the words a person would say.
/// Stress is ignored, because the dictionary reduces "point" in decimals.
private func expectSpoken(_ cases: [(String, String)], bundled: Bool, sourceLocation: SourceLocation = #_sourceLocation) throws {
  for british in [false, true] {
    let g2p = try engine(bundled, british: british)
    func plain(_ text: String) -> String {
      g2p.phonemize(text: text).0.filter { !"ˈˌ".contains($0) }.split(separator: " ").joined(separator: " ")
    }
    for (text, words) in cases {
      #expect(plain(text) == plain(words), "\(text)", sourceLocation: sourceLocation)
    }
  }
}

@Test(arguments: [false, true])
func numbersInSentences(bundled: Bool) throws {
  try expectSpoken([
    ("About 1,000,000 people came.", "About one million people came."),
    ("It grew 12.5 times.", "It grew twelve point five times."),
    ("The 21st visitor", "The twenty first visitor"),
    ("Born in 1984.", "Born in nineteen eighty four."),
    ("Born in 2026.", "Born in twenty twenty six."),
    ("Exactly 2,026 people", "Exactly two thousand twenty six people")
  ], bundled: bundled)
}

@Test(arguments: [false, true])
func pricesInSentences(bundled: Bool) throws {
  try expectSpoken([
    ("It costs $25 now.", "It costs twenty five dollars now."),
    ("It costs $1 now.", "It costs one dollar now."),
    ("It costs $4.99 now.", "It costs four dollars and ninety nine cents now."),
    ("It costs $1,250.75 now.", "It costs one thousand two hundred fifty dollars and seventy five cents now."),
    ("It costs £20 or $30.", "It costs twenty pounds or thirty dollars."),
    ("It costs $5 million now.", "It costs five million dollars now."),
    ("It costs $2.5 billion now.", "It costs two point five billion dollars now."),
    ("It costs $5. 10 people came.", "It costs five dollars. Ten people came."),
    ("It costs $5, 10 people came.", "It costs five dollars, ten people came."),
    ("It costs $5; 10 people came.", "It costs five dollars; ten people came."),
    ("It costs $5 for 10 people.", "It costs five dollars for ten people.")
  ], bundled: bundled)
}

@Test(arguments: [false, true])
func rangesInSentences(bundled: Bool) throws {
  try expectSpoken([
    ("It costs $5-10 now.", "It costs five dollars—ten dollars now."),
    ("It costs $5–10 now.", "It costs five dollars—ten dollars now."),
    ("It costs $5—10 now.", "It costs five dollars—ten dollars now."),
    ("It costs $5 - 10 now.", "It costs five dollars — ten dollars now."),
    ("It costs $5 – 10 now.", "It costs five dollars — ten dollars now."),
    ("It costs $5 – $10 now.", "It costs five dollars — ten dollars now."),
    ("It costs $4.99–10.50 now.", "It costs four dollars and ninety nine cents—ten dollars and fifty cents now."),
    ("It costs $5 — 10 people came.", "It costs five dollars — ten people came."),
    ("About 5–10 people", "About five—ten people")
  ], bundled: bundled)
}

@Test(arguments: [false, true])
func apostrophesInAndAroundNumbers(bundled: Bool) throws {
  for mark in ["'", "\u{2019}"] {
    try expectSpoken([
      ("Exactly 1'000 people", "Exactly one thousand people"),
      ("Exactly 2'026 people", "Exactly two thousand twenty six people"),
      ("Exactly 1'234'567 people", "Exactly one million two hundred thirty four thousand five hundred sixty seven people"),
      ("It grew 1'000.5 times.", "It grew one thousand point five times."),
      ("It costs $1'250.75 now.", "It costs one thousand two hundred fifty dollars and seventy five cents now."),
      ("The '90s were loud.", "The nineties were loud.")
    ].map { ($0.0.replacing("'", with: mark), $0.1) }, bundled: bundled)
  }
}

@Test(arguments: [false, true])
func negativePricesInSentences(bundled: Bool) throws {
  try expectSpoken([
    ("It is -$5 now.", "It is minus five dollars now."),
    ("It is $-5 now.", "It is minus five dollars now."),
    ("It is $–5 now.", "It is minus five dollars now."),
    ("It is -$4.99 now.", "It is minus four dollars and ninety nine cents now."),
    ("It is -£1,250 now.", "It is minus one thousand two hundred fifty pounds now."),
    ("-$5", "minus five dollars"),
    ("It is CHF$-5 now.", "It is CHF minus five dollars now."),
    // The mathematical minus, U+2212.
    ("It is \u{2212}$5 now.", "It is minus five dollars now."),
    ("It is $\u{2212}5 now.", "It is minus five dollars now."),
    ("It is \u{2212}$4.99 now.", "It is minus four dollars and ninety nine cents now."),
    ("It is $\u{2212}4.99 now.", "It is minus four dollars and ninety nine cents now."),
    ("It is \u{2212}£1,250.75 now.", "It is minus one thousand two hundred fifty pounds and seventy five pence now."),
    // These dashes are not a minus.
    ("It costs $5-$10 now.", "It costs five dollars—ten dollars now."),
    ("It costs $5–$10 now.", "It costs five dollars—ten dollars now."),
    ("It costs 10€-20€ now.", "It costs ten—twenty euros now."),
    ("It costs 10€–20€ now.", "It costs ten—twenty euros now."),
    ("10€—20 people came.", "Ten—twenty people came."),
    ("10€— 20 people came.", "Ten— twenty people came."),
    // After a space the sign belongs to the next number.
    ("In 2026 $-5 was lost.", "In twenty twenty six minus five dollars was lost."),
    ("In 2026 $\u{2212}5 was lost.", "In twenty twenty six minus five dollars was lost."),
    ("It costs less - $5 now.", "It costs less — five dollars now."),
    ("It costs less—$5 now.", "It costs less—five dollars now.")
  ], bundled: bundled)
}

/// The system tagger does not always see a number in "100k" and "5m".
@Test(arguments: [false, true])
func pricesWithALetterSuffix(bundled: Bool) throws {
  let g2p = try engine(bundled)
  for sentence in ["*", "It is * now.", "We lost *.", "A * loss was reported."] {
    for (amount, words) in [
      ("$100k", "wˈʌn hˈʌndɹəd kˈA dˈɑləɹz"), ("$5m", "fˈIv ˈɛm dˈɑləɹz"), ("$1.5M", "wˈʌn pYnt fˈIv ˈɛm dˈɑləɹz"),
      ("-$100k", "mˈInəs wˈʌn hˈʌndɹəd kˈA dˈɑləɹz"), ("$-100k", "mˈInəs wˈʌn hˈʌndɹəd kˈA dˈɑləɹz"),
      ("$-5m", "mˈInəs fˈIv ˈɛm dˈɑləɹz"), ("\u{2212}$5m", "mˈInəs fˈIv ˈɛm dˈɑləɹz"),
      ("$\u{2212}5m", "mˈInəs fˈIv ˈɛm dˈɑləɹz"), ("-$.50", "mˈInəs fˈɪfti sˈɛnts")
    ] {
      let text = sentence.replacing("*", with: amount)
      let actual = g2p.phonemize(text: text).0
      #expect(actual.contains(words), "\(text): \(actual)")
      #expect(actual.contains("mˈInəs") == words.contains("mˈInəs"), "\(text): \(actual)")
    }
  }
  #expect(g2p.phonemize(text: "We sold 100k for $5.").0.components(separatedBy: "dˈɑləɹz").count == 2)
}

@Test(arguments: [false, true])
func minusOfAPriceAddsNoSecondSpace(bundled: Bool) throws {
  let g2p = try engine(bundled)
  for text in ["Balance: -$5", "He said, -$5.", "It is CHF$-5 now."] {
    #expect(!g2p.phonemize(text: text).0.contains("  "), "\(text)")
  }
}
