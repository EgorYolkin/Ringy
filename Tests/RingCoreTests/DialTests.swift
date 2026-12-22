#if os(macOS)
import AppKit
import RingCore
@testable import Ringy
import XCTest

final class DialTests: XCTestCase {
  func testAirDropRequiresFilesAndServiceSupport() {
    let pdf = URL(fileURLWithPath: "sample.pdf")
    let image = URL(fileURLWithPath: "sample.HEIC")
    let folder = URL(fileURLWithPath: "folder", isDirectory: true)
    let unavailable = Set(Tool.allCases).subtracting([.airDrop])
    XCTAssertFalse(Ring([]).tools.contains(.airDrop))
    for selection in [[image], [pdf], [folder], [image, pdf], [pdf, folder]] {
      let ring = Ring(selection)
      XCTAssertEqual(ring.tools.last, .airDrop)
      XCTAssertEqual(ring.files, selection)
      XCTAssertEqual(Ring(selection, supported: unavailable).tools, Array(ring.tools.dropLast()))
      XCTAssertNil(ring.selectionText(.airDrop))
      XCTAssertThrowsError(try ring.process(.airDrop))
    }
    XCTAssertFalse(Ring([folder, pdf]).tools.contains(.duplicate))
  }

  @MainActor
  func testLabelsMatchTheirDropTargets() {
    _ = NSApplication.shared
    let pdf = URL(fileURLWithPath: "sample.pdf")
    let folder = URL(fileURLWithPath: "folder", isDirectory: true)
    let audio = URL(fileURLWithPath: "sample.m4a")
    let noSharing = Set(Tool.allCases).subtracting([.airDrop])
    let rings = [
      Ring([]), Ring([folder]), Ring([pdf, pdf]), Ring([audio]), Ring([pdf]),
      Ring([folder], supported: noSharing), Ring([pdf], supported: noSharing),
    ]
    for ring in rings {
      let dial = Dial(ring) { _ in XCTFail("Hover must not perform an action") }
      let center = NSPoint(x: dial.bounds.midX, y: dial.bounds.midY)
      for index in ring.tools.indices {
        let offset = DialSector(ring: ring, index: index).labelOffset
        let label = NSPoint(x: center.x + offset.width, y: center.y + offset.height)
        dial.hover(label)
        XCTAssertEqual(dial.selected, index, ring.tools[index].rawValue)
        dial.hover(center)
        XCTAssertNil(dial.selected)
      }
    }
  }

  @MainActor
  func testSeamsAndLiftedEdge() {
    _ = NSApplication.shared
    let dial = Dial(Ring([])) { _ in XCTFail("Unexpected action") }
    let center = NSPoint(x: dial.bounds.midX, y: dial.bounds.midY)
    dial.hover(NSPoint(x: center.x, y: center.y - 140))
    XCTAssertNil(dial.selected)
    let edge = NSPoint(x: center.x + 143, y: center.y - 143)
    dial.hover(edge)
    XCTAssertNil(dial.selected)
    dial.hover(NSPoint(x: center.x + 100, y: center.y - 100))
    XCTAssertEqual(dial.selected, 0)
    dial.hover(edge)
    let reducedMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    XCTAssertEqual(dial.selected, reducedMotion ? nil : 0)
    dial.hover(NSPoint(x: center.x + 160, y: center.y - 160))
    XCTAssertNil(dial.selected)
  }

  @MainActor
  func testQuickToolsReceivesFirstClickThroughGlass() throws {
    _ = NSApplication.shared
    var actions: [Tool] = []
    let dial = Dial(Ring([])) { actions.append($0) }
    let panel = NSPanel(contentRect: dial.bounds, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    panel.contentView = dial
    func click(x: CGFloat, y: CGFloat) throws {
      let point = NSPoint(x: dial.bounds.midX + x, y: dial.bounds.midY + y)
      let location = dial.convert(point, to: nil)
      let event = try XCTUnwrap(NSEvent.mouseEvent(with: .leftMouseDown, location: location,
        modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber, context: nil,
        eventNumber: 1, clickCount: 1, pressure: 1))
      let target = try XCTUnwrap(dial.hitTest(location))
      XCTAssertTrue(target.acceptsFirstMouse(for: event))
      target.mouseDown(with: event)
    }

    try click(x: 0, y: 0)
    XCTAssertTrue(actions.isEmpty)
    try click(x: 100, y: -100)
    XCTAssertEqual(actions, [.awake])
  }
}
#endif
