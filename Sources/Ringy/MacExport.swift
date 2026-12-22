#if os(macOS)
import AVFoundation
import AppKit
import PDFKit
import RingCore
import UniformTypeIdentifiers

func document(_ file: URL) throws -> PDFDocument {
  guard let pdf = PDFDocument(url: file), !pdf.isLocked, pdf.pageCount > 0 else {
    throw ProcessingError("Unreadable, empty or locked PDF")
  }
  return pdf
}

func exportPDF(_ tool: Tool, files: [URL]) throws -> [URL] {
  guard let file = files.first else { return [] }
  let pdf = try document(file)
  func save(_ output: PDFDocument, label: String) throws -> URL {
    try Output.make(beside: file, suffix: label, extension: "pdf") { target in
      let options: [PDFDocumentWriteOption: Any] = tool == .compact
        ? [.saveImagesAsJPEGOption: true, .optimizeImagesForScreenOption: true] : [:]
      guard output.write(to: target, withOptions: options) else {
        throw ProcessingError("Cannot save PDF")
      }
    }
  }
  if tool == .split {
    return try (0..<pdf.pageCount).map { index in
      guard let page = pdf.page(at: index) else { throw ProcessingError("Missing PDF page") }
      let part = PDFDocument()
      part.insert(page, at: 0)
      return try save(part, label: "Page \(index + 1)")
    }
  }
  for next in files.dropFirst() {
    let source = try document(next)
    for index in 0..<source.pageCount {
      guard let page = source.page(at: index) else { throw ProcessingError("Missing PDF page") }
      pdf.insert(page, at: pdf.pageCount)
    }
  }
  return [try save(pdf, label: tool.rawValue)]
}

func convert(_ file: URL, to target: URL, tool: Tool) throws {
  if [.audio, .mp4, .mute, .trim].contains(tool) {
    try exportMedia(file, to: target, tool: tool)
    return
  }
  let image: CGImage
  if tool == .pdfImage {
    // PDFPage only weakly references its document. Keep it alive through rasterization.
    image = try withExtendedLifetime(document(file)) { pdf in
      guard let page = pdf.page(at: 0),
        let bitmap = page.thumbnail(of: NSSize(width: 1800, height: 1800), for: .cropBox)
          .cgImage(forProposedRect: nil, context: nil, hints: nil)
      else { throw ProcessingError("Cannot render page") }

      return bitmap
    }
  } else {
    guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
      let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let width = properties[kCGImagePropertyPixelWidth] as? Int,
      let height = properties[kCGImagePropertyPixelHeight] as? Int
    else { throw ProcessingError("Unreadable image") }
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: max(1, max(width, height) / (tool == .resize ? 2 : 1)),
    ]
    guard let bitmap = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    else { throw ProcessingError("Cannot decode image") }
    image = bitmap
  }
  let type: UTType = target.pathExtension == "png" ? .png : .jpeg
  let options = [kCGImageDestinationLossyCompressionQuality: tool == .compress ? 0.55 : 0.92]
  guard let output = CGImageDestinationCreateWithURL(
    target as CFURL, type.identifier as CFString, 1, nil)
  else { throw ProcessingError("Cannot create image") }
  CGImageDestinationAddImage(output, image, options as CFDictionary)
  guard CGImageDestinationFinalize(output) else { throw ProcessingError("Image write failed") }
}

// Called only on the export queue. Wait before publishing the temporary file.
private func exportMedia(_ file: URL, to target: URL, tool: Tool) throws {
  let asset = AVURLAsset(url: file)
  let audioOnly = target.pathExtension == "m4a"
  let preset = audioOnly ? AVAssetExportPresetAppleM4A : AVAssetExportPresetMediumQuality
  var source: AVAsset = asset
  if tool == .mute {
    let movie = AVMutableComposition()
    guard let video = asset.tracks(withMediaType: .video).first,
      let track = movie.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
    else { throw ProcessingError("No video track") }
    try track.insertTimeRange(video.timeRange, of: video, at: .zero)
    track.preferredTransform = video.preferredTransform
    source = movie
  }
  guard let session = AVAssetExportSession(asset: source, presetName: preset) else {
    throw ProcessingError("Unsupported media")
  }
  session.outputURL = target
  session.outputFileType = audioOnly ? .m4a : .mp4
  if tool == .trim {
    session.timeRange = CMTimeRange(start: .zero, duration: CMTimeMinimum(
      asset.duration, CMTime(seconds: 10, preferredTimescale: 600)))
  }
  let done = DispatchSemaphore(value: 0)
  session.exportAsynchronously { done.signal() }
  done.wait()
  guard session.status == .completed else {
    throw session.error ?? ProcessingError("Media export failed")
  }
}
#endif
