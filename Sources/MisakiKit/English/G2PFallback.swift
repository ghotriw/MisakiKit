import Foundation

/// A neural (or any other) fallback for words that the lexicon and the rules cannot pronounce.
///
/// Added in this fork: upstream hard-wires an MLX BART network here. This fork leaves the
/// choice to the application (BART on Core AI, eSpeak, or nothing).
public protocol G2PFallback {
  /// Phonemes for `token` and a rating (upstream's BART used 1), or `nil` if the word cannot be pronounced.
  /// With `nil` the word is treated as unknown and replaced by `EnglishG2P`'s `unk` string.
  func phonemes(for token: MToken) -> (phonemes: String, rating: Int)?
}

/// Locations of the BART character maps shipped with this package (`{us,gb}_bart_config.json`),
/// for fallbacks that live in other targets and cannot reach this target's resource bundle.
public enum MisakiResources {
  public static func bartConfigURL(british: Bool) -> URL? {
    Bundle.module.url(forResource: "\(british ? "gb" : "us")_bart_config", withExtension: "json", subdirectory: "Resources")
  }
}
