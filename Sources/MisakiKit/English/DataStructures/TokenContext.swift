import Foundation

class TokenContext {
  var futureVowel: Bool?
  var futureTo: Bool
  /// Nothing is spoken between this position and the next pause.
  /// `futureVowel` is also nil when an unknown word follows.
  var endsPhrase: Bool
  
  init(futureVowel: Bool? = nil, futureTo: Bool = false, endsPhrase: Bool = true) {
    self.futureVowel = futureVowel
    self.futureTo = futureTo
    self.endsPhrase = endsPhrase
  }
}
