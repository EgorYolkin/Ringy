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

// Segoe MDL2 Assets code points.
private extension Tool {
  var glyph: UInt16 {
    switch self {
    case .jpeg: 0xE8AB
    case .png: 0xE91B
    case .compress, .compact: 0xE896
    case .resize: 0xE73F
    case .pdfImage: 0xE8B9
    case .text: 0xE8A5
    case .merge: 0xE8C8
    case .split, .trim: 0xE8C6
    case .mp4: 0xE714
    case .mute: 0xE74F
    case .audio: 0xE8D6
    case .path: 0xE71B
    case .name: 0xE8AC
    case .duplicate: 0xE8C8
    case .reveal: 0xE8B7
    case .awake: 0xE945
    case .clipboard: 0xE77F
    case .time: 0xE823
    case .home: 0xE80F
    }
  }
}

private func writeLabel(_ text: String, to buffer: UnsafeMutablePointer<UInt16>?) {
  var length = 0
  for scalar in text.unicodeScalars {
    guard length + scalar.utf16.count < 64 else { break }
    for unit in scalar.utf16 {
      buffer?[length] = unit
      length += 1
    }
  }
  buffer?[length] = 0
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
    callbacks.angle = { Float(current.angle(at: Int($0))) }
    callbacks.glyph = { current.tools[Int($0)].glyph }
    callbacks.hub = { title, detail in
      let hub = current.hub(shortcut: "Ctrl+Alt")
      writeLabel(hub.title, to: title)
      writeLabel(hub.detail, to: detail)
    }
    callbacks.label = { index, buffer in
      writeLabel(current.tools[Int(index)].rawValue, to: buffer)
    }
    callbacks.execute = { index in perform(current.tools[Int(index)]) }
    if runRing(callbacks) != 0 { fatalError("Cannot register Ringy drag target") }
  }
}
#endif
