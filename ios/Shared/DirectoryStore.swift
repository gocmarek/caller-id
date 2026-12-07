import Foundation

enum DirectoryStore {
  private enum StoreError: LocalizedError {
    case unavailableContainer
    case invalidEntries

    var errorDescription: String? {
      switch self {
      case .unavailableContainer:
        return "Brak dostępu do wspólnego katalogu aplikacji i rozszerzenia (App Groups)."
      case .invalidEntries:
        return "Lista zawiera nieprawidłowy numer lub pustą etykietę."
      }
    }
  }

  static func load() throws -> [String: String] {
    let url = try directoryURL()
    let data: Data
    do {
      data = try Data(contentsOf: url)
    } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
      return [:]
    }
    let entries = try JSONDecoder().decode([String: String].self, from: data)
    try validate(entries)
    return entries
  }

  static func save(_ entries: [String: String]) throws {
    try validate(entries)
    let data = try JSONEncoder().encode(entries)
    try data.write(
      to: directoryURL(),
      options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
    )
  }

  private static func directoryURL() throws -> URL {
    guard
      let group = Bundle.main.object(forInfoDictionaryKey: "CallerIDAppGroup") as? String,
      let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
    else {
      throw StoreError.unavailableContainer
    }
    return container.appendingPathComponent("caller-directory.json")
  }

  private static func validate(_ entries: [String: String]) throws {
    for (number, label) in entries {
      guard number.range(of: #"^[1-9][0-9]{1,14}$"#, options: .regularExpression) != nil,
        !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      else {
        throw StoreError.invalidEntries
      }
    }
  }
}
