#if EnableMLX
import Foundation

// MARK: - Configuration
struct BARTConfig: Decodable {
  let bosTokenId: Int
  let dModel: Int
  let decoderAttentionHeads: Int
  let decoderFFNDim: Int
  let decoderLayers: Int
  let encoderAttentionHeads: Int
  let encoderFFNDim: Int
  let encoderLayers: Int
  let eosTokenId: Int

  enum CodingKeys: String, CodingKey {
    case bosTokenId = "bos_token_id"
    case dModel = "d_model"
    case decoderAttentionHeads = "decoder_attention_heads"
    case decoderFFNDim = "decoder_ffn_dim"
    case decoderLayers = "decoder_layers"
    case encoderAttentionHeads = "encoder_attention_heads"
    case encoderFFNDim = "encoder_ffn_dim"
    case encoderLayers = "encoder_layers"
    case eosTokenId = "eos_token_id"
  }
}
#endif
