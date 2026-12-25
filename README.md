# MisakiKit

MisakiKit converts American and British English text into phonemes for text-to-speech engines such as Kokoro. The core uses dictionaries and pronunciation rules and has no external dependencies.

```swift
import MisakiKit

let g2p = EnglishG2P()
let (phonemes, tokens) = g2p.phonemize(text: "Hello world!")
print(phonemes) // həlˈO wˈɜɹld!
```

## Features

- American and British English pronunciation.
- Context-sensitive word pronunciation. In “I will record a record”, the verb and noun carry stress on different syllables.
- Numbers, currency amounts, abbreviations and acronyms such as `42`, `3.14`, `$12.50`, `Dr.` and `NASA`.
- Punctuation, per-token phonemes and inline pronunciation and stress overrides.
- Optional BART inference with MLX or Core AI, or a custom pronunciation provider.

## Installation

Use Swift 6.2 or later. Add this dependency to `Package.swift` and link the `MisakiKit` product to your target.

```swift
.package(url: "https://github.com/ghotriw/MisakiKit", from: "1.0.0")
```

| Products | Minimum OS | Model weights |
| --- | --- | --- |
| `MisakiKit` | iOS 18 / macOS 15 | Bundled English POS weights |
| + `MisakiMLXFallback` | iOS 18 / macOS 15 | Bundled US and GB weights |
| + `MisakiCoreAIFallback` | iOS 27 / macOS 27 | Supplied by your app |

## Usage

American English is the default. Set `british: true` to use British English.

```swift
let us = EnglishG2P()
let gb = EnglishG2P(british: true)

print(us.phonemize(text: "The car.").0) // ðə kˈɑɹ.
print(gb.phonemize(text: "The car.").0) // ðə kˈɑː.
```

### Offline English tagging

The default initializer `EnglishG2P()` uses Apple Natural Language and does not throw. For consistent tagging without system language assets, load the bundled English averaged perceptron once and reuse the instance.

```swift
let offline = try EnglishG2P(tagger: .bundled)
let (phones, _) = offline.phonemize(text: "I have read it.")
print(phones) // ˌI hæv ɹˈɛd ɪt.
```

Pass `british: true` before `tagger:` for British pronunciation. The `tagger:` initializer throws only if `.bundled` fails to load the model.

Both tokenizers keep English clock times such as `3:47`, `1:06` and `03.45pm` in one token with their original spelling and range. A dotted time requires a meridiem, as in `3.47p.m.` or `3.47 p.m.`. Bare `12.30` remains a decimal. An explicit ratio such as `ratio is 1:10` keeps its colon.

The core includes about **2.82 MiB (2.95 MB)** of uncompressed resources for the [NLTK English perceptron](Sources/MisakiKit/Resources/POS/LICENSE.txt), including the weights and tag dictionary. These files ship even with system tagging, but only `.bundled` loads them into memory. See the [benchmark and packing instructions](Benchmarks/POS/README.md).

## Custom pronunciation

Use `[word](/phonemes/)` to specify how a name or unfamiliar word should sound. The marker `ˈ` indicates primary stress and `ˌ` indicates secondary stress.

```swift
let greeting = g2p.phonemize(text: "Hello, [Misaki](/misˈɑki/)!")
print(greeting.0) // həlˈO, misˈɑki!
```

To change stress while keeping the dictionary pronunciation, use a numeric override. Here `(0)` reduces the stress on “Hello”.

```swift
print(g2p.phonemize(text: "[Hello](0) world!").0) // həlˌO wˈɜɹld!
```

## Tokens

`phonemize(text:)` returns the full phoneme string and an array of `MToken` values. Use the tokens to inspect individual pronunciations or associate a word with its phonemes in a reader.

```swift
for token in tokens {
    print(token.text, token.phonemes ?? "❓")
}
// Hello həlˈO
// world wˈɜɹld
// ! !
```

Each token also exposes its part-of-speech tag (`tag`), text range (`tokenRange`) and trailing whitespace (`whitespace`). The range refers to the string you passed in, so `text[token.tokenRange]` returns the word. For `[word](/phonemes/)` it covers only the word inside the brackets, and a marked phrase forms one token. If a stress mark covers only part of a word, as in `[wal](2)king`, the range also includes the markup inside it. Use `token.text` for the word itself.

## Threads and memory

`EnglishG2P` and `MLXBartFallback` are not thread-safe. Use an instance from one thread at a time or create one per thread. Dictionaries load once per dialect and are shared by all instances, so only the first `EnglishG2P` of a dialect is slow to create.

## Neural fallback

When the dictionaries and rules cannot pronounce a word, `EnglishG2P` returns the `unk` marker (default `❓`). To generate a pronunciation instead, choose a BART fallback below or implement `G2PFallback`. Use the same `british` setting for the converter and fallback.

### MLX

Link `MisakiMLXFallback` alongside `MisakiKit` and enable the `EnableMLX` trait in the package declaration. Both US and GB weights are bundled with the MLX product.

```swift
.package(url: "https://github.com/ghotriw/MisakiKit", from: "1.0.0", traits: ["EnableMLX"])
```

```swift
import MisakiKit
import MisakiMLXFallback

let fallback = try MLXBartFallback()
let g2p = EnglishG2P(fallback: fallback)
```

### Core AI

Link `MisakiCoreAIFallback` alongside `MisakiKit` on iOS 27+ or macOS 27+. Your app supplies the model directory. For US English it must contain `bart-us-encoder-fp32.aimodel` and `bart-us-decoder-fp32.aimodel`. For British English, replace `us` with `gb`.

```swift
import MisakiKit
import Dispatch
import MisakiCoreAIFallback

let fallback = try await CoreAIBartFallback(british: false, modelsDirectory: modelsDirectory)
DispatchQueue.global().async {
    let g2p = EnglishG2P(fallback: fallback)
    print(g2p.phonemize(text: "Hello, World!").0)
}
```

**Call `phonemize` off the main thread.** Core AI inference blocks the caller. Invoking the fallback on the main thread triggers a precondition failure.

## Custom fallback

Implement `G2PFallback` to look up unknown words in your own dictionary. Return `nil` to use the converter’s `unk` marker. Words already handled by the built-in dictionaries and rules bypass the fallback.

```swift
struct NameFallback: G2PFallback {
    func phonemes(for token: MToken) -> (phonemes: String, rating: Int)? {
        guard token.text.lowercased() == "zelvori" else { return nil }
        return ("zɛlvˈɔɹi", 1)
    }
}

let names = EnglishG2P(fallback: NameFallback())
print(names.phonemize(text: "Zelvori").0) // zɛlvˈɔɹi
```

## Development

Run `swift test` for the core. The Core AI model tests are skipped unless `MISAKI_BART_MODELS` points to a directory with the `.aimodel` bundles. `swift build --package-path Tests/Consumer` checks that an app can link the core together with the fallback products.

## Credits and license

Based on [Misaki](https://github.com/hexgrad/misaki) and [MisakiSwift 1.0.6](https://github.com/mlalma/MisakiSwift/tree/1.0.6) by mlalma, including the [resource path fix](https://github.com/mlalma/MisakiSwift/pull/6). Licensed under [Apache 2.0](LICENSE).
