import Foundation
import MisakiKit

func benchmark(_ mode: String, input: URL, directory: URL) throws {
  guard mode == "apple" || mode == "offline" else { throw CocoaError(.fileReadInvalidFileName) }
  let rows = try String(contentsOf: input, encoding: .utf8).split(separator: "\n").map(String.init)
  let start = ProcessInfo.processInfo.systemUptime
  let model = try mode == "apple" ? EnglishG2P() : EnglishG2P(tagger: .bundled)
  let ready = ProcessInfo.processInfo.systemUptime
  var output: [[Any]] = []
  var first = ready
  for row in rows {
    let (phones, tokens) = model.phonemize(text: row)
    output.append([phones, tokens.map(\.text), tokens.map { $0.phonemes ?? "❓" }])
    if output.count == 1 { first = ProcessInfo.processInfo.systemUptime }
  }
  let end = ProcessInfo.processInfo.systemUptime
  var usage = rusage()
  getrusage(RUSAGE_SELF, &usage)
  let metrics = "\(mode) \((ready-start)*1000) \((first-ready)*1000) \((end-ready)*1000) \(Double(usage.ru_maxrss)/1048576)"
  print(metrics)
  let file = directory.appendingPathComponent(mode)
  try metrics.write(to: file.appendingPathExtension("txt"), atomically: true, encoding: .utf8)
  try JSONSerialization.data(withJSONObject: output).write(to: file.appendingPathExtension("json"))
}
#if os(iOS)
import UIKit
class Scene: UIResponder, UIWindowSceneDelegate {}
class Delegate: UIResponder, UIApplicationDelegate {
  func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
    let config = UISceneConfiguration(name: nil, sessionRole: session.role)
    config.delegateClass = Scene.self
    return config
  }
  func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
    DispatchQueue.global().async {
      do {
        let input = Bundle.main.bundleURL.appendingPathComponent("input.txt")
        try benchmark(CommandLine.arguments.last ?? "", input: input, directory: .documentsDirectory)
      } catch {
        print(error)
        exit(1)
      }
      exit(0)
    }
    return true
  }
}
UIApplicationMain(CommandLine.argc, CommandLine.unsafeArgv, nil, NSStringFromClass(Delegate.self))
#else
guard CommandLine.arguments.count == 4 else {
  print("Usage: POSBenchmark apple|offline input.txt output-directory")
  exit(1)
}
try benchmark(CommandLine.arguments[1], input: URL(fileURLWithPath: CommandLine.arguments[2]),
              directory: URL(fileURLWithPath: CommandLine.arguments[3]))
#endif
