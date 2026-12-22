import Foundation

package enum Tool: String, CaseIterable {
  case jpeg = "JPEG", png = "PNG", compress = "Shrink", resize = "Half size"
  case pdfImage = "Page 1 PNG", text = "PDF text", merge = "Merge", split = "Split"
  case compact = "Small PDF", mp4 = "MP4", mute = "Mute", audio = "M4A", trim = "First 10s"
  case path = "Path", name = "Name", duplicate = "Duplicate", reveal = "Show"
  #if os(macOS)
  case airDrop = "AirDrop"
  #endif
  case awake = "Awake", clipboard = "Clipboard", time = "Copy time", home = "Home"
}

package struct Ring {
  package enum Kind: String {
    case image = "Photo", pdf = "PDF", video = "Video", audio = "Audio"
    case files = "Files", utilities = "Quick Tools"

    init(file: URL) {
      guard !file.hasDirectoryPath else { self = .files; return }
      switch file.pathExtension.lowercased() {
      case "jpg", "jpeg", "png", "bmp", "tif", "tiff", "heic", "heif": self = .image
      case "pdf": self = .pdf
      case "mov", "mp4", "m4v", "avi", "wmv": self = .video
      case "wav", "aiff", "mp3", "m4a", "flac", "aac", "wma": self = .audio
      default: self = .files
      }
    }
  }

  package let files: [URL]
  package let kind: Kind
  package let tools: [Tool]

  package init(_ files: [URL], supported: Set<Tool> = Set(Tool.allCases)) {
    self.files = files
    let first = files.first.map(Kind.init(file:)) ?? .utilities
    kind = files.dropFirst().allSatisfy { Kind(file: $0) == first } ? first : .files
    let single = files.count == 1
    var choices: [Tool] = []
    switch kind {
    case .image: choices = [.jpeg, .png, .compress, .resize]
    case .pdf: choices = single ? [.compact, .pdfImage, .text, .split] : [.merge]
    case .video: choices = [.mp4, .mute, .audio, .trim]
    case .audio: choices = [.audio, .trim]
    case .utilities: choices = [.awake, .clipboard, .time, .home]
    case .files: break
    }
    if !files.isEmpty {
      choices += [.path, .name, .reveal]
      if !files.contains(where: { $0.hasDirectoryPath }) { choices.append(.duplicate) }
      #if os(macOS)
      choices.append(.airDrop)
      #endif
    }
    tools = choices.filter(supported.contains)
  }

  // The top seam starts sector zero. Angles increase clockwise in screen coordinates.
  package func angle(at index: Int) -> Double {
    (Double(index) + 0.5) * 360 / Double(tools.count) - 90
  }

  package func hub(shortcut: String) -> (title: String, detail: String) {
    guard let first = files.first else { return (kind.rawValue, shortcut) }
    guard files.count == 1 else { return (kind.rawValue, "\(files.count) files") }
    guard !first.hasDirectoryPath,
      let bytes = try? first.resourceValues(forKeys: [.fileSizeKey]).fileSize
    else { return (first.lastPathComponent, kind.rawValue) }
    return (first.lastPathComponent,
      ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file))
  }

  package func sector(x: Double, y: Double, radii: ClosedRange<Double> = 74...174) -> Int? {
    guard !tools.isEmpty, radii.contains(hypot(x, y)) else { return nil }
    let index = Int(floor(atan2(x, -y) * Double(tools.count) / (2 * .pi)))
    return (index + tools.count) % tools.count
  }

  package func selectionText(_ tool: Tool) -> String? {
    switch tool {
    case .path: return files.map(\.path).joined(separator: "\n")
    case .name: return files.map(\.lastPathComponent).joined(separator: "\n")
    case .time: return ISO8601DateFormatter().string(from: Date())
    default: return nil
    }
  }
}

package enum Output {
  // Publish a completed sibling without ever replacing another process's file.
  package static func make(
    beside file: URL, suffix: String, extension ext: String, write: (URL) throws -> Void
  ) throws -> URL {
    let manager = FileManager.default
    let base = file.deletingPathExtension().lastPathComponent + " " + suffix
    let directory = file.deletingLastPathComponent()
    let temporary = directory.appendingPathComponent(".ringy-" + UUID().uuidString)
      .appendingPathExtension(ext)
    defer { try? manager.removeItem(at: temporary) }
    try write(temporary)
    for number in 1...10000 {
      let name = number == 1 ? base : "\(base) \(number)"
      let result = directory.appendingPathComponent(name).appendingPathExtension(ext)
      if manager.fileExists(atPath: result.path) { continue }
      try manager.moveItem(at: temporary, to: result)
      return result
    }
    throw CocoaError(.fileWriteFileExists)
  }
}
