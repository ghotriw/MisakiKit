enum PronunciationOverrides {
  // Upstream uses the past-tense vowel for these non-third-person present forms.
  // DEFAULT already has the correct present pronunciation in each dialect.
  static func apply(to golds: inout [String: Any]) {
    for word in ["read", "reread", "wound"] {
      guard var forms = golds[word] as? [String: Any],
            let present = forms["DEFAULT"] as? String else { continue }
      forms["VBP"] = present
      golds[word] = forms
    }
  }
}
