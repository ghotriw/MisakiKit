enum PronunciationOverrides {
  // Upstream uses the past-tense vowel for these non-third-person present forms.
  // DEFAULT already has the correct present pronunciation in each dialect.
  static func apply(to golds: inout [String: Pronunciation]) {
    for word in ["read", "reread", "wound"] {
      guard case .forms(var forms)? = golds[word],
            let present = forms["DEFAULT"] ?? nil else { continue }
      forms["VBP"] = present
      golds[word] = .forms(forms)
    }
  }
}
