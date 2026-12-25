/// Translates ranges of the text without markup back to the text that the caller passed in.
struct SourceMap {
  private struct Segment {
    let clean: Int
    let source: Int
  }

  private let source: String
  private var segments: [Segment] = []

  init(source: String) {
    self.source = source
  }

  /// Records that the text at UTF-8 offset `clean` is copied from `index` in the source.
  mutating func append(clean: Int, from index: String.Index) {
    segments.append(Segment(clean: clean, source: source.utf8.distance(from: source.startIndex, to: index)))
  }

  /// Replaces the ranges of `tokens`, which are in text order, with ranges of the source.
  func restoreRanges(of tokens: [MToken], in clean: String) {
    var segment = 0
    var cursor = (offset: 0, index: source.startIndex)
    var cleanCursor = (offset: 0, index: clean.startIndex)

    func sourceIndex(_ position: String.Index, isEnd: Bool) -> String.Index {
      cleanCursor.offset += clean.utf8.distance(from: cleanCursor.index, to: position)
      cleanCursor.index = position
      let offset = cleanCursor.offset
      // Tokens can share or repeat a position, so allow a step back.
      while segment > 0, segments[segment].clean > offset || (isEnd && segments[segment].clean == offset) { segment -= 1 }
      // An end that touches the next segment still belongs to the text before it.
      while segment + 1 < segments.count,
            segments[segment + 1].clean < offset || (!isEnd && segments[segment + 1].clean == offset) { segment += 1 }
      let target = segments[segment].source + offset - segments[segment].clean
      cursor.index = source.utf8.index(cursor.index, offsetBy: target - cursor.offset)
      cursor.offset = target
      return cursor.index
    }

    guard !segments.isEmpty else { return }
    for token in tokens {
      let lower = sourceIndex(token.tokenRange.lowerBound, isEnd: false)
      let upper = sourceIndex(token.tokenRange.upperBound, isEnd: true)
      token.tokenRange = lower..<max(lower, upper)
    }
  }
}
