import MisakiCoreAIFallback
import MisakiKit
import MisakiMLXFallback

let phonemes = EnglishG2P().phonemize(text: "Hello world!").0
precondition(phonemes == "həlˈO wˈɜɹld!", phonemes)
print(phonemes)
