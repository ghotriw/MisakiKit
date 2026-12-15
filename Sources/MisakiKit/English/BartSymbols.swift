import Foundation

/// Grapheme and phoneme maps of the BART network, read from `{us,gb}_bart_config.json`.
/// Mirrors upstream's `EnglishFallbackNetwork` and the Python reference `g2p_bart.py`.
package struct BartSymbols: Sendable {
  package static let unknownTokenId = 3
  /// Encoder positions are 64; two are taken by BOS and EOS.
  package static let maxGraphemes = 62

  package let bos: Int
  package let eos: Int
  private let graphemeToToken: [Character: Int]
  private let phonemes: [Character]

  package init(configData: Data) throws {
    struct Config: Decodable {
      let graphemeChars: String
      let phonemeChars: String
      let bosTokenId: Int
      let eosTokenId: Int
      enum CodingKeys: String, CodingKey {
        case graphemeChars = "grapheme_chars", phonemeChars = "phoneme_chars"
        case bosTokenId = "bos_token_id", eosTokenId = "eos_token_id"
      }
    }
    let config = try JSONDecoder().decode(Config.self, from: configData)
    bos = config.bosTokenId
    eos = config.eosTokenId
    var map: [Character: Int] = [:]
    for (index, character) in config.graphemeChars.enumerated() { map[character] = index }  // later duplicates win
    graphemeToToken = map
    phonemes = Array(config.phonemeChars)
  }

  /// `[BOS] + one id per character (3 if unknown) + [EOS]`; words over 62 characters are cut.
  package func encode(_ text: String) -> [Int] {
    [bos] + text.prefix(Self.maxGraphemes).map { graphemeToToken[$0] ?? Self.unknownTokenId } + [eos]
  }

  /// Ids at or below 3 (pad, BOS, EOS, unknown) carry no phoneme.
  package func decode(_ tokens: [Int]) -> String {
    var result = ""
    for token in tokens where token > Self.unknownTokenId && token < phonemes.count {
      result.append(phonemes[token])
    }
    return result
  }
}
