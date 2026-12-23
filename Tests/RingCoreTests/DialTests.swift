#if os(macOS)
import AppKit
import RingCore
@testable import Ringy
import SwiftUI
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
      Ring([pdf, audio]),
    ]
    for ring in rings {
      let dial = Dial(ring) { _ in XCTFail("Hover must not perform an action") }
      let center = NSPoint(x: dial.bounds.midX, y: dial.bounds.midY)
      for index in ring.tools.indices {
        let offset = DialSector(ring: ring, index: index).labelOffset
        let label = NSPoint(x: center.x + offset.width, y: center.y + offset.height)
        dial.hover(label)
        XCTAssertEqual(dial.selected, index, ring.tools[index].rawValue)
        // The seam between sectors must stay inactive, even with one sector lifted.
        let next = DialSector(ring: ring, index: (index + 1) % ring.tools.count).labelOffset
        let gap = NSPoint(x: center.x + (offset.width + next.width) / 2,
          y: center.y + (offset.height + next.height) / 2)
        dial.hover(gap)
        XCTAssertNil(dial.selected)
        dial.hover(center)
        XCTAssertNil(dial.selected)
      }
    }
  }

  @MainActor
  func testQuickToolsFillTheFourQuadrants() {
    _ = NSApplication.shared
    let dial = Dial(Ring([])) { _ in XCTFail("Hover must not perform an action") }
    let center = NSPoint(x: dial.bounds.midX, y: dial.bounds.midY)
    func hoveredTool(atX x: CGFloat, y: CGFloat) -> Tool? {
      dial.hover(NSPoint(x: center.x + x, y: center.y + y))
      return dial.selected.map { dial.ring.tools[$0] }
    }

    // Both ends of every arc are active, well beyond the icon and its label.
    let quadrants: [(CGFloat, CGFloat, Tool)] = [
      (-1, -1, .home), (1, -1, .awake), (-1, 1, .time), (1, 1, .clipboard),
    ]
    for (x, y, tool) in quadrants {
      XCTAssertEqual(hoveredTool(atX: x * 12, y: y * 140), tool)
      XCTAssertEqual(hoveredTool(atX: x * 140, y: y * 12), tool)
      XCTAssertNil(hoveredTool(atX: x * 140, y: 0))
      XCTAssertNil(hoveredTool(atX: 0, y: y * 140))
      XCTAssertNil(hoveredTool(atX: x * 60, y: y * 60))
      XCTAssertNil(hoveredTool(atX: x * 140, y: y * 140))
    }
  }

  @MainActor
  func testSelectionContrastAndSystemSymbols() {
    func luminance(_ color: Color, in environment: EnvironmentValues) -> Double {
      let rgb = color.resolve(in: environment)
      return 0.2126 * Double(rgb.linearRed) + 0.7152 * Double(rgb.linearGreen)
        + 0.0722 * Double(rgb.linearBlue)
    }

    for scheme in [ColorScheme.light, .dark] {
      var environment = EnvironmentValues()
      environment.colorScheme = scheme
      let accents: [Color] = [
        .accentColor, .blue, .purple, .pink, .red, .orange, .yellow, .green, .gray, .black, .white,
      ]
      for accent in accents {
        let colors = DialSelection(accent: accent.resolve(in: environment))
        let text = luminance(colors.foreground, in: environment)
        let background = luminance(colors.background, in: environment)
        let contrast = (max(text, background) + 0.05) / (min(text, background) + 0.05)
        XCTAssertGreaterThanOrEqual(contrast, 4.5, "\(accent) in \(scheme)")
      }
    }
    for tool in Tool.allCases {
      XCTAssertNotNil(NSImage(systemSymbolName: tool.symbol, accessibilityDescription: nil),
        tool.rawValue)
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
  func testReopeningDuringDismissalKeepsTheNewDialVisible() async throws {
    _ = NSApplication.shared
    let frame = NSRect(origin: NSPoint(x: -20_000, y: -20_000), size: Dial.frameSize)
    let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    panel.hidesOnDeactivate = false
    defer { panel.orderOut(nil) }

    let first = Dial(Ring([])) { _ in XCTFail("Dismissal must not invoke a tool") }
    first.present(in: panel)
    XCTAssertTrue(Dial.active(in: panel) === first)
    try await Task.sleep(nanoseconds: 80_000_000)
    first.dismiss()
    XCTAssertNil(Dial.active(in: panel))
    XCTAssertTrue(panel.ignoresMouseEvents)

    let next = Dial(Ring([])) { _ in XCTFail("Reopening must not invoke a tool") }
    next.present(in: panel)
    XCTAssertFalse(panel.ignoresMouseEvents)
    try await Task.sleep(nanoseconds: 500_000_000)
    // Keep the first view alive so its completion handler sees the replacement.
    withExtendedLifetime(first) {
      XCTAssertTrue(Dial.active(in: panel) === next)
      XCTAssertEqual(panel.alphaValue, 1, accuracy: 0.01)
    }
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
