/// Extra structure that a lexical class cannot describe.
enum TokenKind: Equatable {
  enum TemperatureUnit: String {
    case celsius = "Celsius"
    case fahrenheit = "Fahrenheit"
  }

  case plain
  case abbreviation
  case time(hour: Int, minute: Int, meridiem: String?)
  case temperature(value: String, unit: TemperatureUnit)
}
