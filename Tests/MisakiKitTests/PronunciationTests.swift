import Testing
@testable import MisakiKit

@Test(arguments: [false, true])
func functionWordsAreStressedAtTheEndOfAPhrase(bundled: Bool) throws {
  let g2p = try engine(bundled)
  #expect(g2p.phonemize(text: "Yes, I will.").0 == "jˈɛs, ˌI wˈɪl.")
  #expect(g2p.phonemize(text: "I will go.").0.contains(" wɪl "))
}

@Test(arguments: [false, true])
func unknownWordsDoNotEndThePhrase(bundled: Bool) throws {
  let g2p = try engine(bundled)
  #expect(g2p.phonemize(text: "I have zblorgs.").0.contains(" hæv "))
  #expect(g2p.phonemize(text: "I have zblorgs_qwxz.").0.contains(" hæv "))
  #expect(g2p.phonemize(text: "Have you seen this Zelvori?").0.contains(" ðɪs "))
}

@Test(arguments: [false, true])
func digitTwoBetweenLettersReadsAsTo(bundled: Bool) throws {
  let g2p = try engine(bundled)
  #expect(g2p.phonemize(text: "file2name").0 == "fˈIltənˈAm")
  #expect(g2p.phonemize(text: "file2_name").0.contains("tˈu"))
}

@Test func bundledAbbreviationsDoNotEndTheSentence() throws {
  let g2p = try engine(true)
  #expect(g2p.phonemize(text: "Cats vs. dogs").0 == g2p.phonemize(text: "Cats versus dogs").0)
  #expect(g2p.phonemize(text: "No. 5").0 == g2p.phonemize(text: "number 5").0)
  #expect(g2p.phonemize(text: "No.5 is here").0 == g2p.phonemize(text: "number 5 is here").0)
  #expect(g2p.phonemize(text: "Is it? No.5 left.").0.contains("nˈO"))
  #expect(g2p.phonemize(text: "approx. 5").0 == g2p.phonemize(text: "approximately 5").0)
  for text in ["e.g. apples", "i.e. apples", "pears, etc. were"] {
    #expect(!g2p.phonemize(text: text).0.contains("."), "\(text)")
  }
  #expect(g2p.phonemize(text: "No. I said no.").0.hasPrefix("nˈO."))
  #expect(g2p.phonemize(text: "Pears, etc. The end").0.contains(". "))
}

@Test func abbreviationsKeepSentencePauses() throws {
  let g2p = try engine(true)
  for text in ["Is it ready? No.\n2 days left.", "Did he win? No. 3 others did.", "“Ready?” No. 3 others did.",
               "“Did he win?” “No. 3 others did.”", "Are there any? — No. 3 left.", "Any? (No. 3 left.)",
               "“Will you come?” she asked. “No. 10 people is enough.”", "He asked me, \"No. 10 or more?\"",
               "I told him: No. 3 times is enough.", "We tried! No. 3 left."] {
    #expect(g2p.phonemize(text: text).0.contains("nˈO."), "\(text)")
  }
  #expect(g2p.phonemize(text: "We chose No. 5.").0.contains("nˈʌmbəɹ fˈIv"))
  #expect(g2p.phonemize(text: "I like pears, etc. People agree.").0.contains("ɛtsˈɛTəɹə. "))
  #expect(g2p.phonemize(text: "It weighs 5 kg approx. We left.").0.contains("əpɹˈɑksəmətli. "))
  for word in ["approx.", "vs.", "e.g.", "i.e.", "etc."] {
    #expect(g2p.phonemize(text: "It weighs " + word).0.hasSuffix("."), "\(word)")
  }
}

@Test func etcKeepsThePauseBeforeQuotesAndDigits() throws {
  let g2p = try engine(true)
  for text in ["“I like pears, etc.” She left.", "I like pears (apples, etc.) We left.", "Pens, etc. “Yes,” he said.",
               "We sell pens, etc. 10 people came.", "“It weighs 5 kg, etc.”"] {
    #expect(g2p.phonemize(text: text).0.contains("ɛtsˈɛTəɹə."), "\(text)")
  }
  for text in ["Pens (paper, etc.) were sold.", "Pens, etc., were sold."] {
    #expect(!g2p.phonemize(text: text).0.contains("ɛtsˈɛTəɹə."), "\(text)")
  }
}

@Test(arguments: [false, true])
func irishNamesStartWithTheLetterO(bundled: Bool) throws {
  let g2p = try engine(bundled)
  for name in ["Shea", "Henry", "Casey", "Leary"] {
    let expected = "ˌO" + g2p.phonemize(text: name).0
    #expect(g2p.phonemize(text: "O'" + name).0 == expected)
    #expect(g2p.phonemize(text: "O’" + name).0 == expected)
  }
  #expect(g2p.phonemize(text: "five o'clock").0 == "fˈIv əklˈɑk")
  // Other contractions keep their known part.
  #expect(g2p.phonemize(text: "shouldn't've").0.hasPrefix("ʃˈʊdᵊnt"))
}

@Test func versusNeverEndsASentenceBeforeItsOperand() throws {
  let g2p = try engine(true)
  for text in ["The Beatles vs. The Rolling Stones", "Us vs. Them", "Plan A vs. A new plan", "Beatles vs. “The Who”"] {
    #expect(g2p.phonemize(text: text).0 == g2p.phonemize(text: text.replacing("vs.", with: "versus")).0, "\(text)")
  }
}

/// These are missing from the dictionary, where "re" alone is the prefix of "re-enter".
@Test(arguments: [false, true])
func contractionsSoundLikeAWordAndItsEnding(bundled: Bool) throws {
  let g2p = try engine(bundled)
  for (text, phonemes) in [
    ("who're", "hˌuəɹ"), ("there're", "ðɛɹəɹ"), ("what're", "wˌʌtəɹ"), ("who've", "hˌuv"), ("I'd've", "ˌIdəv"),
    ("that'll", "ðætəl"), ("where'd", "wˌɛɹd"), ("that'd", "ðætəd")
  ] {
    for text in [text, text.replacing("'", with: "\u{2019}")] {
      let actual = g2p.phonemize(text: text + " gone").0
      #expect(actual.hasPrefix(phonemes + " "), "\(text): \(actual)")
    }
  }
}

/// "'d" is a syllable in "would" and "had", but not in an old past tense.
@Test(arguments: [false, true])
func apostropheDFollowsTheWordClass(bundled: Bool) throws {
  let g2p = try engine(bundled)
  for (text, phonemes) in [
    ("I think this'd be nice", "ðɪsəd"), ("my wife'd go", "wˈIfəd"), ("and which'd be better", "wˌɪʧəd"),
    ("James'd go", "ʤˈAmzəd"), ("He look'd at him", "lˈʊkt"), ("She kiss'd him", "kˈɪst"), ("He turn'd away", "tˈɜɹnd")
  ] {
    let words = g2p.phonemize(text: text).0.split(separator: " ")
    #expect(words.contains(Substring(phonemes)), "\(text): \(words)")
  }
}

@Test(arguments: [false, true])
func articlesContinueThePhrase(bundled: Bool) throws {
  let g2p = try engine(bundled)
  #expect(g2p.phonemize(text: "He has a...").0.contains(" hæz "))
  #expect(g2p.phonemize(text: "It could be a... surprise").0.contains(" bi "))
}

/// Capitals can stress a word or fill a headline. They must not turn common words into acronyms.
@Test(arguments: [false, true])
func wordsInCapitalsAreNotSpelledOut(bundled: Bool) throws {
  for british in [false, true] {
    let g2p = try engine(bundled, british: british)
    func plain(_ text: String) -> String { g2p.phonemize(text: text).0.filter { !"ˈˌ".contains($0) } }
    for text in ["What are you doing?", "We will go with them.", "She said that they were here.", "You have what I had."] {
      #expect(plain(text.uppercased()) == plain(text), "\(text)")
    }
    #expect(plain("You ARE right, do NOT touch it.") == plain("You are right, do not touch it."))
  }
}

@Test(arguments: [false, true])
func acronymsAreStillSpelledOut(bundled: Bool) throws {
  let g2p = try engine(bundled)
  var acronyms = [("BBC", "bˌibˌisˈi"), ("UK", "jˌukˈA"), ("USA", "jˌuˌɛsˈA"), ("US", "jˌuˈɛs"), ("FBI", "ˌɛfbˌiˈI"),
                  ("CEO", "sˌiˌiˈO"), ("HR", "ˌAʧˈɑɹ")]
  if bundled {
    // The system tagger does not see names here. "aws" and "gis" also look like plurals of dictionary words.
    acronyms += [("IT", "ˌItˈi"), ("ACH", "ˌAsˌiˈAʧ"), ("AWS", "ˌAdˌʌbᵊljuˈɛs"), ("GIS", "ʤˌiˌIˈɛs"), ("SOS", "ˌɛsˌOˈɛs"),
                 ("AT&T", "ˌAtˈi ænd tˈi")]
  }
  for (acronym, letters) in acronyms {
    for text in ["The \(acronym) is here.", "WHAT IS THE \(acronym)?"] {
      #expect(g2p.phonemize(text: text).0.contains(letters), "\(text)")
    }
  }
}

@Test(arguments: [false, true])
func hyphenatedPrefixesUseTheirOwnEntry(bundled: Bool) throws {
  let g2p = try engine(bundled)
  for (text, phonemes) in [
    ("a non-stop flight", "nˌɑnstˈɑp"), ("Non-fiction books", "nˈɑn fˈɪkʃən"), ("a NON-SMOKING area", "nˈɑn smˈOkɪŋ"),
    ("They re-elected him", "ɹˌi əlˈɛktᵻd"), ("a multi-user system", "mˈʌlti jˈuzəɹ"), ("a de-escalation", "di ˌɛskəlˈAʃən")
  ] {
    let actual = g2p.phonemize(text: text).0
    // The system tagger can keep the compound in one token, without a space and with weaker stress.
    func plain(_ text: String) -> String { text.filter { !"ˈˌ ".contains($0) } }
    #expect(plain(actual).contains(plain(phonemes)), "\(text): \(actual)")
    #expect(!actual.contains("❓"), "\(text): \(actual)")
  }
  #expect(!g2p.phonemize(text: "a pas-de-deux").0.contains("di"))
}
