#if EnableMLX
import MLX
import MLXNN

final class BARTLayerNorm: LayerNorm {
  init(dimensions: Int, weight: MLXArray, bias: MLXArray) {
    super.init(dimensions: dimensions)
    update(parameters: .unflattened(["weight": weight, "bias": bias]))
  }
}
#endif
