import Foundation
import RingCore
import XCTest

final class RingTests: XCTestCase {
  func testContext() {
    let pdf = URL(fileURLWithPath: "a.PDF")
    let image = URL(fileURLWithPath: "b.heic")
    XCTAssertEqual(Ring([image]).kind, .image)
    XCTAssertTrue(Ring([pdf]).tools.contains(.split))
    XCTAssertFalse(Ring([pdf, pdf]).tools.contains(.split))
    XCTAssertTrue(Ring([pdf, pdf]).tools.contains(.merge))
    XCTAssertFalse(Ring([pdf, image]).tools.contains(.merge))
    XCTAssertEqual(Ring([pdf, image]).selectionText(.name), "a.PDF\nb.heic")
    XCTAssertTrue(Ring([]).tools.contains(.awake))
    XCTAssertEqual(Ring([URL(fileURLWithPath: "folder.jpg", isDirectory: true)]).kind, .files)
    XCTAssertEqual(Ring([image], supported: [.jpeg, .path]).tools, [.jpeg, .path])
  }

  func testClockwiseAndCancel() {
    let ring = Ring([])
    XCTAssertNil(ring.sector(x: 0, y: 0))
    XCTAssertNil(ring.sector(x: 0, y: 175))
    XCTAssertNil(ring.sector(x: 0, y: 73))
    XCTAssertEqual(ring.sector(x: -1, y: -100), 3)
    XCTAssertEqual(ring.sector(x: 1, y: -100), 0)
    for dial in [ring, Ring([URL(fileURLWithPath: "a.jpg")])] {
      for index in dial.tools.indices {
        let radians = dial.angle(at: index) * .pi / 180
        XCTAssertEqual(dial.sector(x: 124 * cos(radians), y: 124 * sin(radians)), index)
      }
    }
    XCTAssertEqual(ring.sector(x: 100, y: 0), 1)
    XCTAssertEqual(ring.sector(x: 0, y: 100), 2)
    XCTAssertEqual(ring.sector(x: -100, y: 0), 3)
  }

  func testPublishAndFailure() throws {
    let manager = FileManager.default
    let folder = URL(fileURLWithPath: manager.currentDirectoryPath)
      .appendingPathComponent(UUID().uuidString)
    try manager.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? manager.removeItem(at: folder) }
    let original = folder.appendingPathComponent("a.txt")
    try Data([0]).write(to: original)
    func save(_ byte: UInt8) throws -> URL {
      try Output.make(beside: original, suffix: "copy", extension: "txt") { target in
        try Data([byte]).write(to: target)
        if byte == 3 { throw CocoaError(.fileWriteUnknown) }
      }
    }
    let first = try save(1)
    let second = try save(2)
    XCTAssertThrowsError(try save(3))
    XCTAssertEqual(try Data(contentsOf: original), Data([0]))
    XCTAssertEqual(try Data(contentsOf: first), Data([1]))
    XCTAssertEqual(try Data(contentsOf: second), Data([2]))
    XCTAssertEqual(try manager.contentsOfDirectory(atPath: folder.path).count, 3)
  }
}
