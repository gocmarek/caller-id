import CallKit

final class CallDirectoryHandler: CXCallDirectoryProvider {
  override func beginRequest(with context: CXCallDirectoryExtensionContext) {
    do {
      let directory = try DirectoryStore.load()
      let entries = directory.compactMap { number, label in
        Int64(number).map { (number: $0, label: label) }
      }.sorted { $0.number < $1.number }

      if context.isIncremental {
        context.removeAllIdentificationEntries()
      }
      for entry in entries {
        context.addIdentificationEntry(
          withNextSequentialPhoneNumber: entry.number,
          label: entry.label
        )
      }
      context.completeRequest(completionHandler: nil)
    } catch {
      context.cancelRequest(withError: error)
    }
  }
}
