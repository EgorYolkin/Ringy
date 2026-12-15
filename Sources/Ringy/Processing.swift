import Foundation
import RingCore

struct ProcessingError: LocalizedError {
  let errorDescription: String?
  init(_ message: String) { errorDescription = message }
}

extension Ring {
  func process(_ tool: Tool) throws -> [URL] {
    guard tools.contains(tool) else { throw ProcessingError("Unavailable action") }
    #if os(macOS)
    if tool == .merge || tool == .split || tool == .compact {
      return try exportPDF(tool, files: files)
    }
    #endif
    return try files.map { file in
      let ext: String
      switch tool {
      case .duplicate: ext = file.pathExtension
      case .jpeg, .compress: ext = "jpg"
      case .png, .resize, .pdfImage: ext = "png"
      case .audio: ext = "m4a"
      case .trim: ext = kind == .audio ? "m4a" : "mp4"
      case .mute, .mp4: ext = "mp4"
      default: throw ProcessingError("Not an export action")
      }
      return try Output.make(beside: file, suffix: tool.rawValue, extension: ext) { target in
        if tool == .duplicate {
          try FileManager.default.copyItem(at: file, to: target)
        } else {
          try convert(file, to: target, tool: tool)
        }
      }
    }
  }
}
