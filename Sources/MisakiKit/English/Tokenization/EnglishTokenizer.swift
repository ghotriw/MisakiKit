protocol EnglishTokenizer {
  var recognizesNumericTokens: Bool { get }
  func tokenize(_ text: String) -> [MToken]
}

extension EnglishTokenizer {
  // A dot needs a meridiem. Leave a separate a.m./p.m. token to the abbreviation rules.
  func clockTime(in text: String, at start: String.Index) -> (end: String.Index, kind: TokenKind)? {
    guard text[start].isNumber else { return nil }
    if start > text.startIndex {
      let previous = text.index(before: start)
      if text[previous] == ":", previous > text.startIndex,
         text[text.index(before: previous)].isNumber { return nil }
    }
    let clock = #/([01]?[0-9]|2[0-3])([:.])([0-5][0-9])(AM|PM|am|pm|[ap]\.m\.|[AP]\.M\.)?(?![\p{L}\d_]|[:.]\d)/#
    guard let time = text[start...].prefixMatch(of: clock),
          let hour = Int(time.1), let minute = Int(time.3) else { return nil }
    let end = time.range.upperBound
    let separate = text[end...].prefixMatch(of: #/[ \t]+(?:[ap]\.m\.|[AP]\.M\.)(?!\w)/#) != nil
    if time.4 != nil || separate {
      guard (1...12).contains(hour) else { return nil }
    } else {
      guard time.2 == ":" else { return nil }
      let ratio = #/\bratio(?:\s+(?:is|was|of))?\s*[:=]?\s*$/#.ignoresCase()
      if text[..<start].suffix(64).firstMatch(of: ratio) != nil { return nil }
    }
    let suffix = time.4.map { $0.filter { $0.isLetter }.uppercased() }
    return (end, .time(hour: hour, minute: minute, meridiem: suffix))
  }
}
