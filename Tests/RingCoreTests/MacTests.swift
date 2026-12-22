#if os(macOS)
import AppKit
import PDFKit
import RingCore
@testable import Ringy
import XCTest

final class MacTests: XCTestCase {
  private func makeFolder() throws -> URL {
    let manager = FileManager.default
    let folder = URL(fileURLWithPath: manager.currentDirectoryPath)
      .appendingPathComponent(UUID().uuidString)
    try manager.createDirectory(at: folder, withIntermediateDirectories: true)
    addTeardownBlock { try manager.removeItem(at: folder) }

    return folder
  }

  @MainActor
  func testFirstPagePNGContainsPageContent() throws {
    let input = try makeFolder().appendingPathComponent("red.pdf")
    let pdf = PDFDocument()
    let image = NSImage(size: NSSize(width: 80, height: 40), flipped: false) { rect in
      NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1).setFill()
      rect.fill()
      return true
    }
    pdf.insert(try XCTUnwrap(PDFPage(image: image)), at: 0)
    XCTAssertTrue(pdf.write(to: input))

    let output = try XCTUnwrap(Ring([input]).process(.pdfImage).first)
    let bitmap = try XCTUnwrap(NSBitmapImageRep(data: Data(contentsOf: output)))
    let color = try XCTUnwrap(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?
      .usingColorSpace(.sRGB))
    // Color profiles can change the components. A blank or grayscale PNG must fail.
    XCTAssertGreaterThan(color.redComponent, max(color.greenComponent, color.blueComponent) + 0.5)
    XCTAssertGreaterThan(color.alphaComponent, 0.9)
  }

  @MainActor
  func testDialAndExports() throws {
    _ = NSApplication.shared
    let folder = try makeFolder()
    let input = folder.appendingPathComponent("dial.png")
    let ring = Ring([input])
    let view = Dial(ring) { _ in XCTFail("Hover must not execute a tool") }
    view.hover(NSPoint(x: view.bounds.midX + 48, y: view.bounds.midY - 115))
    XCTAssertEqual(view.selected, 0)
    let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: bitmap)
    let pixels = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    try pixels.write(to: input)
    for tool in [Tool.jpeg, .compress, .resize, .duplicate] {
      let output = try XCTUnwrap(ring.process(tool).first)
      let result = try XCTUnwrap(NSBitmapImageRep(data: Data(contentsOf: output)))
      XCTAssertEqual(result.pixelsWide, tool == .resize ? bitmap.pixelsWide / 2 : bitmap.pixelsWide)
    }
    XCTAssertEqual(try Data(contentsOf: input), pixels)
    let document = PDFDocument()
    let image = try XCTUnwrap(NSImage(data: pixels))
    document.insert(try XCTUnwrap(PDFPage(image: image)), at: 0)
    let pdf = folder.appendingPathComponent("input.pdf")
    XCTAssertTrue(document.write(to: pdf))
    let merged = try XCTUnwrap(Ring([pdf, pdf]).process(.merge).first)
    XCTAssertEqual(PDFDocument(url: merged)?.pageCount, 2)
    let pages = try Ring([merged]).process(.split)
    XCTAssertEqual(pages.map { PDFDocument(url: $0)?.pageCount }, [1, 1])
    let compact = try XCTUnwrap(Ring([merged]).process(.compact).first)
    XCTAssertEqual(PDFDocument(url: compact)?.pageCount, 2)
    let first = try XCTUnwrap(Ring([merged]).process(.pdfImage).first)
    XCTAssertNotNil(NSImage(contentsOf: first))
  }
}
#endif
