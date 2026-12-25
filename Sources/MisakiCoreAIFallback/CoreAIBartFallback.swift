#if canImport(CoreAI)  // the module exists only in the iOS/macOS 27 SDK; older Xcode builds this target empty
import CoreAI
import Dispatch
import Foundation
import MisakiKit

public enum CoreAIBartFallbackError: Error {
  case missingFunction(String)
  case missingConfig
  case unreadableOutput
}

/// misaki's BART fallback on Core AI: two static stages exported by `export_bart.py`
/// (`bart-{us,gb}-encoder-fp32.aimodel`, `bart-{us,gb}-decoder-fp32.aimodel`), greedy decoding on the host.
/// The models are not part of this package: the application passes their location.
@available(iOS 27, macOS 27, *)
public final class CoreAIBartFallback: G2PFallback, @unchecked Sendable {
  static let encoderLength = 64
  static let decoderLength = 50

  private let symbols: BartSymbols
  private let encoder: InferenceFunction
  private let decoder: InferenceFunction

  /// - Parameters:
  ///   - modelsDirectory: folder with the encoder and decoder `.aimodel` bundles of the chosen accent (or pass the URLs of one accent's pair via the other initializer).
  ///   - options: where the models run; defaults to `.default`.
  public convenience init(british: Bool, modelsDirectory: URL, options: SpecializationOptions = .default, onError: (@Sendable (Error) -> Void)? = nil) async throws {
    let accent = british ? "gb" : "us"
    try await self.init(
      british: british,
      encoderURL: modelsDirectory.appendingPathComponent("bart-\(accent)-encoder-fp32.aimodel"),
      decoderURL: modelsDirectory.appendingPathComponent("bart-\(accent)-decoder-fp32.aimodel"),
      options: options, onError: onError)
  }

  public init(british: Bool, encoderURL: URL, decoderURL: URL, options: SpecializationOptions = .default, onError: (@Sendable (Error) -> Void)? = nil) async throws {
    self.onError = onError
    guard let configURL = MisakiResources.bartConfigURL(british: british) else { throw CoreAIBartFallbackError.missingConfig }
    symbols = try BartSymbols(configData: Data(contentsOf: configURL))
    func load(_ url: URL) async throws -> InferenceFunction {
      let model = try await AIModel(contentsOf: url, options: options)
      guard let function = try model.loadFunction(named: "main") else {
        throw CoreAIBartFallbackError.missingFunction(url.lastPathComponent)
      }
      return function
    }
    encoder = try await load(encoderURL)
    decoder = try await load(decoderURL)
  }

  /// Phonemes for a word; throws if Core AI fails. Async form for callers that can await.
  public func phonemes(forWord word: String) async throws -> String {
    let ids = symbols.encode(word)
    let (le, ld) = (Self.encoderLength, Self.decoderLength)
    var idsPadded = [Int32](repeating: 0, count: le)
    var mask = [Float](repeating: 0, count: le)
    for (i, v) in ids.enumerated() { idsPadded[i] = Int32(v); mask[i] = 1 }

    let maskArray = Self.makeArray(mask, shape: [1, le])
    var encoded = try await encoder.run(inputs: [
      "ids": NDArray(scalars: idsPadded, shape: [1, le]),
      "mask": maskArray,
    ])
    guard let hidden = encoded.remove("hidden")?.ndArray else { throw CoreAIBartFallbackError.unreadableOutput }

    var sequence: [Int32] = [Int32(symbols.bos)]
    var output: [Int] = []
    for step in 0..<ld {
      if step == ld - 1 { break }  // limit reached (upstream forces EOS here, which decodes to nothing)
      var decIDs = [Int32](repeating: 0, count: ld)
      var onehot = [Float](repeating: 0, count: ld)
      for (j, v) in sequence.enumerated() { decIDs[j] = v }
      onehot[sequence.count - 1] = 1
      var result = try await decoder.run(inputs: [
        "dec_ids": NDArray(scalars: decIDs, shape: [1, ld]),
        "pos_onehot": Self.makeArray(onehot, shape: [1, ld]),
        "enc_hidden": hidden,
        "enc_mask": maskArray,
      ])
      guard let logitsArray = result.remove("logits")?.ndArray else { throw CoreAIBartFallbackError.unreadableOutput }
      let logits = try Self.floats(logitsArray)
      guard let next = logits.indices.max(by: { logits[$0] < logits[$1] }) else { throw CoreAIBartFallbackError.unreadableOutput }
      if next == symbols.eos { break }
      output.append(next)
      sequence.append(Int32(next))
    }
    return symbols.decode(output)
  }

  /// `G2PFallback` is synchronous (`EnglishG2P.phonemize` is), so this blocks the calling thread until
  /// Core AI answers. The inference itself runs on a dedicated serial queue, not on Swift Concurrency's
  /// cooperative pool, so this code never waits for a pool thread. Still, **call `phonemize` from a
  /// background thread** (`DispatchQueue.global()`, `Thread`), not from the main thread (that is a
  /// precondition failure, as blocking it would freeze the UI) and not from many `async` tasks at once:
  /// Core AI's own internals may need pool threads, and blocked callers can starve them.
  /// Calls are serialized (`InferenceFunction`'s thread safety is not documented).
  /// Returns `nil` on any Core AI error; the error goes to `onError` if given.
  public func phonemes(for token: MToken) -> (phonemes: String, rating: Int)? {
    precondition(!Thread.isMainThread, "CoreAIBartFallback blocks until Core AI answers: call phonemize off the main thread")
    lock.lock()
    defer { lock.unlock() }
    let word = token.text
    let box = ResultBox()
    let semaphore = DispatchSemaphore(value: 0)
    Task(executorPreference: Self.executor) { [self] in
      do { box.value = try await phonemes(forWord: word) } catch { onError?(error) }
      semaphore.signal()
    }
    semaphore.wait()
    return box.value.map { ($0, 1) }
  }

  private static let executor = QueueExecutor(queue: DispatchQueue(label: "misaki.coreai-bart", qos: .userInitiated))

  private let lock = NSLock()
  private let onError: (@Sendable (Error) -> Void)?

  private final class ResultBox: @unchecked Sendable { var value: String? }

  private static func makeArray(_ values: [Float], shape: [Int]) -> NDArray {
    var array = NDArray(shape: shape, scalarType: .float32)
    let view = array.mutableView(as: Float.self)
    if var span = view.contiguousElements {
      for index in 0..<values.count { span[index] = values[index] }
    }
    return array
  }

  private static func floats(_ array: NDArray) throws -> [Float] {
    let view = array.view(as: Float.self)
    guard let elements = view.contiguousElements else { throw CoreAIBartFallbackError.unreadableOutput }
    return elements.withUnsafeBufferPointer { Array($0) }
  }
}
/// Runs tasks on one dispatch queue instead of the cooperative pool.
private final class QueueExecutor: TaskExecutor, @unchecked Sendable {
  let queue: DispatchQueue
  init(queue: DispatchQueue) { self.queue = queue }
  func enqueue(_ job: consuming ExecutorJob) {
    let unowned = UnownedJob(job)
    queue.async { unowned.runSynchronously(on: self.asUnownedTaskExecutor()) }
  }
}

#endif
