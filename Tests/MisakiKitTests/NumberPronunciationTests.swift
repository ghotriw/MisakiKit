import Foundation
import Testing
@testable import MisakiKit

@Test func numbersAreSpelledInWords() {
  let numbers = EnglishNum2Word()
  for (value, words) in [
    (0, "zero"), (99, "ninety-nine"), (100, "one hundred"), (999, "nine hundred and ninety-nine"),
    (1_000, "one thousand"), (1_250, "one thousand, two hundred and fifty"),
    (1_000_000, "one million"), (2_345_678, "two million, three hundred and forty-five thousand, six hundred and seventy-eight"),
    (5_000_000_000, "five billion"), (7_000_000_000_000, "seven trillion"),
    (1_000_000_000_000_000_000, "one quintillion")
  ] {
    #expect(numbers.convert(Decimal(value)) == words)
  }
  #expect(numbers.convert(0, to: .ordinal).lowercased() == "zeroth")
  #expect(numbers.convert(21, to: .ordinal).lowercased() == "twenty-first")
}

/// The same number must sound the same whether it is written in digits or in words.
@Test(arguments: [false, true])
func digitsSoundLikeWords(bundled: Bool) throws {
  for british in [false, true] {
    let g2p = try engine(bundled, british: british)
    for (digits, words) in [
      ("$25", "twenty five dollars"), ("$1", "one dollar"), ("$1,250", "one thousand two hundred fifty dollars"),
      ("$4.99", "four dollars and ninety nine cents"), ("$.50", "fifty cents"), ("$0.50", "fifty cents"),
      ("$2.5", "two dollars and fifty cents"), ("£2,000,000", "two million pounds"),
      ("1,000,000", "one million"), ("5000000000", "five billion"),
      ("3.14", "three point one four"), ("26.2", "twenty six point two"), ("1.2.3", "one two three"),
      ("21st", "twenty first"), ("0th", "zeroth"), ("B52", "B fifty two"), ("24/7", "twenty four seven")
    ] {
      // The dictionary reduces "point" in decimals, so compare without stress marks.
      func plain(_ text: String) -> String { g2p.phonemize(text: text).0.filter { !"ˈˌ".contains($0) } }
      #expect(plain(digits) == plain(words), "\(digits)")
    }
    #expect(g2p.phonemize(text: "Pi is 3.14 exactly.").0.contains("pYnt"))
  }
}

@Test(arguments: [false, true])
func hugeNumbersAreReadDigitByDigit(bundled: Bool) throws {
  let g2p = try engine(bundled)
  let digits = g2p.phonemize(text: "9 2 2 3 3 7 2 0 3 6 8 5 4 7 7 5 8 0 8").0
  #expect(g2p.phonemize(text: "9223372036854775808").0 == digits)
  #expect(g2p.phonemize(text: "$9223372036854775808").0 == digits + " dˈɑləɹz")
}

@Test(arguments: [false, true])
func priceBeforeASentenceThatStartsWithADigit(bundled: Bool) throws {
  let g2p = try engine(bundled)
  for price in ["$4.99", "$5", "3.14"] {
    let text = "It costs \(price). 10 people came."
    let (phones, tokens) = g2p.phonemize(text: text)
    #expect(phones == g2p.phonemize(text: "It costs \(price).").0 + " " + g2p.phonemize(text: "10 people came.").0)
    #expect(tokens.map { $0.text + $0.whitespace }.joined() == text)
  }
}

@Test(arguments: [false, true])
func currencyAppliesToOneAmount(bundled: Bool) throws {
  let g2p = try engine(bundled)
  for (text, amounts) in [
    ("It costs $5, 10 people came.", 1), ("$5 vs. 10", 1), ("$5 approx. 10", 1), ("$5 [or](/ɔɹ/) 10", 1),
    ("$5 vs. $10", 2), ("$5 million vs. 10", 1), ("$5-10", 2), ("$5–10", 2), ("$5—10", 2),
    ("The symbol is $. 10 people came.", 0), ("Is it $? 10 people came.", 0), ("Use $, 10 times.", 0),
    ("The symbol is $ — 10 people came.", 0), ("The symbol is $ – 10 people came.", 0),
    ("The symbol is $ - 10 people came.", 0), ("The symbol is $—10 people came.", 0), ("$-5 now", 1),
    ("$5 - 10", 2), ("$5 – 10", 2), ("$4.99 – 10.50", 2), ("$5 – $10", 2), ("$5 – 10 vs. 20", 2),
    ("It costs $5 — 10 people came.", 1), ("It costs $5 – cheap for 10 people.", 1)
  ] {
    let phones = g2p.phonemize(text: text).0
    #expect(phones.components(separatedBy: "dˈɑləɹz").count - 1 == amounts, "\(text): \(phones)")
  }
}

@Test(arguments: [false, true])
func apostrophesGroupDigits(bundled: Bool) throws {
  let g2p = try engine(bundled)
  for text in ["1'000 people", "2'026 people", "1'234'567 people", "$1'000", "$1'250.75", "1\u{2019}000 people"] {
    let commas = text.replacing("'", with: ",").replacing("\u{2019}", with: ",")
    #expect(g2p.phonemize(text: text).0 == g2p.phonemize(text: commas).0, "\(text)")
  }
  for (text, commas) in [
    ("the 1'000th visitor", "the 1,000th visitor"), ("the 1'000s", "the 1,000s"), ("$1'000's worth", "$1,000's worth"),
    ("10'000°C outside", "10,000°C outside"), ("-10’000°F outside", "-10,000°F outside")
  ] {
    #expect(g2p.phonemize(text: text).0 == g2p.phonemize(text: commas).0, "\(text)")
  }
  #expect(!g2p.phonemize(text: "5'10 tall").0.contains("hˈʌndɹəd"))
}

@Test(arguments: [false, true])
func groupedNumbersAfterLettersAndSignsAreQuantities(bundled: Bool) throws {
  let g2p = try engine(bundled)
  for text in ["CHF1'000 now", "CHF1,000 now", "x1'000 now", "+1'000 now", "+1,000 now"] {
    let actual = g2p.phonemize(text: text).0
    #expect(actual.hasSuffix("wˈʌn θˈWzᵊnd nˈW"), "\(text): \(actual)")
  }
}

@Test(arguments: [false, true])
func longOrdinalsKeepTheirEnding(bundled: Bool) throws {
  let g2p = try engine(bundled)
  #expect(g2p.phonemize(text: "1234567890123456789th now").0.hasSuffix(" ˈAt nˈInθ nˈW"))
  #expect(g2p.phonemize(text: "1234567890123456781st now").0.hasSuffix(" ˈAt fˈɜɹst nˈW"))
}

@Test(arguments: [false, true])
func currencyStaysWithItsAmount(bundled: Bool) throws {
  let g2p = try engine(bundled)
  #expect(g2p.phonemize(text: "$–5 now").0 == g2p.phonemize(text: "$-5 now").0)
  #expect(g2p.phonemize(text: "$20'll be enough").0.hasPrefix("twˈɛnti dˈɑləɹz əl "))
  #expect(g2p.phonemize(text: "It cost $100k and more").0.contains("wˈʌn hˈʌndɹəd kˈA dˈɑləɹz"))
}
