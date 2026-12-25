@testable import MisakiKit

/// A converter with the bundled or the system tagger, for tests that run with both.
func engine(_ bundled: Bool, british: Bool = false, fallback: G2PFallback? = nil) throws -> EnglishG2P {
  try EnglishG2P(british: british, tagger: bundled ? .bundled : .system, fallback: fallback)
}
