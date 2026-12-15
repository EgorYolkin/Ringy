#if os(Windows)
import Foundation
import RingCore
import WindowsHost

private var selection: [URL] = []
private var current = Ring([])

private func wide<Result>(_ string: String, _ body: (UnsafePointer<UInt16>) -> Result) -> Result {
  (Array(string.utf16) + [0]).withUnsafeBufferPointer { body($0.baseAddress!) }
}

private func nativePath(_ url: URL) -> String {
  url.path(percentEncoded: false).replacingOccurrences(of: "/", with: "\\")
    .replacingOccurrences(of: #"^\\([A-Za-z]:)"#, with: "$1", options: .regularExpression)
}

func convert(_ file: URL, to target: URL, tool: Tool) throws {
  let result = wide(nativePath(file)) { source in
    wide(nativePath(target)) { destination in
      wide(tool.rawValue) { exportFile(source, destination, $0) }
    }
  }
  if result != 0 { throw ProcessingError("Export failed: \(result). Check codec and file access.") }
}

private func perform(_ tool: Tool) {
  if let text = current.selectionText(tool) {
    wide(tool == .path ? current.files.map(nativePath).joined(separator: "\r\n") : text, copyText)
    return
  }
  switch tool {
  case .awake: toggleAwake()
  case .clipboard: showClipboard()
  case .home: wide(nativePath(FileManager.default.homeDirectoryForCurrentUser), showFolder)
  case .reveal:
    for folder in Set(current.files.map({ $0.deletingLastPathComponent() })) {
      wide(nativePath(folder), showFolder)
    }
  default:
    do {
      let results = try current.process(tool)
      wide(results.map(nativePath).joined(separator: "\n"), ringMessage)
    } catch { wide(error.localizedDescription, ringMessage) }
  }
}

@main
struct WindowsApp {
  static func main() {
    var callbacks = RingCallbacks()
    callbacks.reset = { selection.removeAll() }
    callbacks.add = { pointer in
      if let pointer {
        selection.append(URL(fileURLWithPath: String(decodingCString: pointer, as: UTF16.self)))
      }
    }
    callbacks.prepare = {
      current = Ring(selection, supported: Set(Tool.allCases).subtracting([.merge, .text, .compact, .split]))
      return Int32(current.tools.count)
    }
    callbacks.sector = { horizontal, vertical in
      Int32(current.sector(x: Double(horizontal), y: Double(vertical)) ?? -1)
    }
    callbacks.label = { index, buffer in
      let title = index < 0 ? current.kind.rawValue : current.tools[Int(index)].rawValue
      for (offset, unit) in title.utf16.enumerated() { buffer?[offset] = unit }
      buffer?[title.utf16.count] = 0
    }
    callbacks.execute = { index in perform(current.tools[Int(index)]) }
    if runRing(callbacks) != 0 { fatalError("Cannot register Ringy drag target") }
  }
}
#endif
