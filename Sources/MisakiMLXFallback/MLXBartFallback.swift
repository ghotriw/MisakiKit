#if EnableMLX
import Foundation
import MisakiKit
import MLX

/// BART pronunciation for words missing from the English lexicon.
///
/// Not thread-safe: use an instance from one thread at a time.
public final class MLXBartFallback: G2PFallback {
  private let symbols: BartSymbols
  private let model: BARTModel

  public init(british: Bool = false) throws {
    let name = british ? "gb_bart" : "us_bart"
    guard let configURL = MisakiResources.bartConfigURL(british: british),
          let weightsURL = Bundle.module.url(
            forResource: name, withExtension: "safetensors", subdirectory: "Resources"
          ) else {
      throw CocoaError(.fileNoSuchFile)
    }
    let data = try Data(contentsOf: configURL)
    symbols = try BartSymbols(configData: data)
    let config = try JSONDecoder().decode(BARTConfig.self, from: data)
    model = try BARTModel(config: config, weights: MLX.loadArrays(url: weightsURL))
  }

  public func phonemes(for token: MToken) -> (phonemes: String, rating: Int)? {
    let ids = symbols.encode(token.text)
    let input = MLXArray(ids).reshaped([1, ids.count])
    let result = symbols.decode(model.generate(inputIds: input).asArray(Int.self))
    return result.isEmpty ? nil : (result, 1)
  }
}
#endif
