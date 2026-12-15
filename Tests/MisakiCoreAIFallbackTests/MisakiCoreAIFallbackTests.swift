import Foundation
import Testing
import MisakiKit
@testable import MisakiCoreAIFallback

/// Reference: Fixtures/bart_ref.tsv (word, input ids, expected output ids from the PyTorch BART).
private struct Row { let word: String; let input: [Int]; let expected: [Int] }

private func rows() throws -> [Row] {
  let url = try #require(Bundle.module.url(forResource: "bart_ref.tsv", withExtension: nil, subdirectory: "Fixtures"))
  return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map { line in
    let c = line.split(separator: "\t", omittingEmptySubsequences: false)
    func ids(_ s: Substring) -> [Int] { s.split(separator: " ").map { Int($0)! } }
    return Row(word: String(c[0]), input: ids(c[1]), expected: ids(c[2]))
  }
}

private func symbols(british: Bool = false) throws -> BartSymbols {
  let url = try #require(MisakiResources.bartConfigURL(british: british))
  return try BartSymbols(configData: Data(contentsOf: url))
}

@Test func testBartInputEncodingMatchesReference() throws {
  let s = try symbols()
  let all = try rows()
  #expect(all.count == 115)
  for r in all { #expect(s.encode(r.word) == r.input, "\(r.word)") }
}

@Test func testBartSymbolsEdgeCases() throws {
  let s = try symbols()
  #expect(s.encode("") == [1, 2])
  #expect(s.encode("naïve").contains(BartSymbols.unknownTokenId))   // ï is not a grapheme
  #expect(s.encode("日本").dropFirst().dropLast() == [3, 3])
  #expect(s.encode(String(repeating: "a", count: 100)).count == 64)  // cut to 62 + BOS + EOS
  #expect(s.decode([1, 2, 3, 0]) == "")
  #expect(try symbols(british: true).encode("Hi").count == 4)
}

#if canImport(CoreAI)
/// Needs the .aimodel files (not in the repo): set MISAKI_BART_MODELS to the folder written by export_bart.py.
@available(iOS 27, macOS 27, *)
@Test(.enabled(if: ProcessInfo.processInfo.environment["MISAKI_BART_MODELS"] != nil, "MISAKI_BART_MODELS not set"))
func testCoreAIMatchesPyTorchReference() async throws {
  let dir = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["MISAKI_BART_MODELS"]))
  let fallback = try await CoreAIBartFallback(british: false, modelsDirectory: dir, options: .cpuOnly)
  let s = try symbols()
  var same = 0
  let all = try rows()
  for r in all {
    let got = try await fallback.phonemes(forWord: r.word)
    if got == s.decode(r.expected) { same += 1 } else { Issue.record("\(r.word): \(got) vs \(s.decode(r.expected))") }
  }
  print("Core AI BART vs PyTorch reference: \(same)/\(all.count)")
  #expect(same == 115)
}

/// End to end: the hook inside EnglishG2P, Unicode and punctuation around unknown words.
@available(iOS 27, macOS 27, *)
@Test(.enabled(if: ProcessInfo.processInfo.environment["MISAKI_BART_MODELS"] != nil, "MISAKI_BART_MODELS not set"))
func testCoreAIFallbackInsideEnglishG2P() async throws {
  let dir = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["MISAKI_BART_MODELS"]))
  let fallback = try await CoreAIBartFallback(british: false, modelsDirectory: dir, options: .cpuOnly)
  // phonemize blocks on Core AI, so it runs on a GCD thread, outside the cooperative pool
  let (ps, usedFallback) = await withCheckedContinuation { (c: CheckedContinuation<(String, Bool), Never>) in
    DispatchQueue.global().async {
      let (ps, tokens) = EnglishG2P(british: false, fallback: fallback).phonemize(text: "“Hello, Zelvori!” naïve — okay…")
      c.resume(returning: (ps, tokens.contains { $0._.rating == 1 }))
    }
  }
  #expect(!ps.contains("❓"))
  #expect(ps.contains("“") && ps.contains("”") && ps.contains("—") && ps.contains("…"))
  #expect(usedFallback)
}
/// Many concurrent callers on GCD threads (the supported way) must neither hang nor disagree.
@available(iOS 27, macOS 27, *)
@Test(.enabled(if: ProcessInfo.processInfo.environment["MISAKI_BART_MODELS"] != nil, "MISAKI_BART_MODELS not set"),
      .timeLimit(.minutes(1)))
func testConcurrentCallersDoNotHang() async throws {
  let dir = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["MISAKI_BART_MODELS"]))
  let fallback = try await CoreAIBartFallback(british: false, modelsDirectory: dir, options: .cpuOnly)
  let words = ["Zelvori", "Hermione", "Zqxvbn", "Bingley"]
  let expected = try await words.asyncMap { try await fallback.phonemes(forWord: $0) }
  let results = await withTaskGroup(of: [String?].self) { group in
    for _ in 0..<64 {  // more callers than cooperative-pool threads
      group.addTask {
        await withCheckedContinuation { (c: CheckedContinuation<[String?], Never>) in
          DispatchQueue.global().async {
            c.resume(returning: words.map { w in
              let t = MToken(text: w, tokenRange: w.startIndex..<w.endIndex, whitespace: "")
              return fallback.phonemes(for: t)?.phonemes
            })
          }
        }
      }
    }
    return await group.reduce(into: []) { $0.append($1) }
  }
  #expect(results.count == 64)
  for r in results { #expect(r == expected) }
}

private extension Sequence {
  func asyncMap<T>(_ f: (Element) async throws -> T) async rethrows -> [T] {
    var out: [T] = []
    for e in self { out.append(try await f(e)) }
    return out
  }
}

#endif

#if EnableMLX
import MLX
import MisakiMLXFallback

@Test func testMLXBart() throws {
  // MLX 0.30.2 also uses the C++ default device for some operations.
  // The task-local override alone still invokes the Metal compiler.
  let previous = Device.defaultDevice()
  Device.setDefault(device: .cpu)
  defer { Device.setDefault(device: previous) }
  try Device.withDefaultDevice(.cpu) {
    let fallback = try MLXBartFallback()
    let maps = try symbols()
    let reference = try rows()
    #expect(reference.count == 115)
    for row in reference {
      let word = row.word
      let token = MToken(text: word, tokenRange: word.startIndex..<word.endIndex, whitespace: "")
      let result = try #require(fallback.phonemes(for: token))
      #expect(result.phonemes == maps.decode(row.expected), "\(word)")
      #expect(result.rating == 1)
    }

    let british = try MLXBartFallback(british: true)
    let g2p = EnglishG2P(british: true, fallback: british)
    let (text, tokens) = g2p.phonemize(text: "Zelvori")
    #expect(!text.contains("❓"))
    #expect(tokens.contains { $0._.rating == 1 })
  }
}
#endif
