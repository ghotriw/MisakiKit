import Foundation

/// A dictionary entry: one pronunciation, or several that depend on the word class or context.
enum Pronunciation: Sendable, Decodable {
  case plain(String)
  /// Keys are Penn tags or their parents, "DEFAULT", and "None" for the end of a phrase.
  /// A `nil` value means that the word is spelled out in that role.
  case forms([String: String?])

  init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    if let phonemes = try? container.decode(String.self) {
      self = .plain(phonemes)
    } else {
      self = .forms(try container.decode([String: String?].self))
    }
  }

  var plain: String? {
    if case .plain(let phonemes) = self { phonemes } else { nil }
  }
}

/// Immutable dictionaries of one dialect, loaded on first use and shared by every `Lexicon`.
struct PronunciationDictionary: Sendable {
  let golds: [String: Pronunciation]
  let silvers: [String: Pronunciation]
  /// Length of the longest key in characters.
  let longestKey: Int

  private static let american = PronunciationDictionary(british: false)
  private static let british = PronunciationDictionary(british: true)

  static func shared(british: Bool) -> PronunciationDictionary {
    british ? Self.british : Self.american
  }

  private init(british: Bool) {
    let accent = british ? "gb" : "us"
    var golds = Self.load("\(accent)_gold")
    PronunciationOverrides.apply(to: &golds)
    let silvers = Self.load("\(accent)_silver")
    longestKey = max(golds.keys.lazy.map(\.count).max() ?? 0, silvers.keys.lazy.map(\.count).max() ?? 0)
    self.golds = Self.grow(golds)
    self.silvers = Self.grow(silvers)
  }

  /// The dictionaries ship inside the package, so a missing or damaged file is a packaging error.
  /// Stop with a clear message instead of turning all text into unknown words.
  private static func load(_ name: String) -> [String: Pronunciation] {
    guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Resources") else {
      fatalError("MisakiKit: \(name).json is missing from the resource bundle")
    }
    do {
      return try JSONDecoder().decode([String: Pronunciation].self, from: Data(contentsOf: url))
    } catch {
      fatalError("MisakiKit: cannot read \(name).json: \(error)")
    }
  }

  /// Adds capitalized and lowercase variants of existing keys. Original entries take priority.
  private static func grow(_ entries: [String: Pronunciation]) -> [String: Pronunciation] {
    var grown = entries
    for (key, value) in entries where key.count >= 2 {
      let lower = key.lowercased(), capitalized = key.capitalized
      let variant = key == lower ? capitalized : (key == lower.capitalized ? lower : key)
      if entries[variant] == nil { grown[variant] = value }
    }
    return grown
  }
}
