#if os(macOS)
import AppKit
import RingCore
@testable import Ringy
import XCTest

final class InteractionTests: XCTestCase {
  func testMenuWaitsForAllExportsAndRestoresAwake() {
    var status = MenuStatus()
    XCTAssertEqual(status.title, "Ringy")
    status.pendingExports += 1
    status.pendingExports += 1
    status.wakeActivity = NSObject()
    XCTAssertEqual(status.title, "Working…")
    status.pendingExports -= 1
    XCTAssertEqual(status.title, "Working…")
    status.pendingExports -= 1
    XCTAssertEqual(status.title, "Awake")
    status.wakeActivity = nil
    XCTAssertEqual(status.title, "Ringy")
  }

  func testShortcutTogglesOnlyOncePerPress() {
    var shortcut = QuickToolsShortcut()
    let keys: NSEvent.ModifierFlags = [.option, .command]
    func press(_ flags: NSEvent.ModifierFlags, menu: Ring.Kind?) -> QuickToolsShortcut.Action? {
      shortcut.action(for: flags, mouseDown: false, visibleMenu: menu)
    }
    XCTAssertEqual(press(keys, menu: nil), .open)
    XCTAssertNil(press(keys, menu: .utilities))
    XCTAssertNil(press([], menu: .utilities))
    XCTAssertEqual(press(keys, menu: .utilities), .close)
    XCTAssertNil(press(keys, menu: nil))
    XCTAssertNil(press(.command, menu: nil))
    XCTAssertEqual(press(keys, menu: nil), .open)
  }

  func testShortcutDoesNotReopenAfterClickOrDrag() {
    var shortcut = QuickToolsShortcut()
    let keys: NSEvent.ModifierFlags = [.option, .command]
    XCTAssertTrue(shortcut.triggered(by: keys, mouseDown: false))
    XCTAssertFalse(shortcut.triggered(by: keys, mouseDown: true))
    XCTAssertFalse(shortcut.triggered(by: keys, mouseDown: false))
    XCTAssertFalse(shortcut.triggered(by: .option, mouseDown: true))
    XCTAssertFalse(shortcut.triggered(by: keys, mouseDown: true))
    XCTAssertFalse(shortcut.triggered(by: keys, mouseDown: false))
    XCTAssertFalse(shortcut.triggered(by: [], mouseDown: false))
    XCTAssertFalse(shortcut.triggered(by: keys.union(.shift), mouseDown: false))
    XCTAssertFalse(shortcut.triggered(by: keys, mouseDown: false))
    XCTAssertFalse(shortcut.triggered(by: .command, mouseDown: false))
    XCTAssertTrue(shortcut.triggered(by: keys, mouseDown: false))
  }

  func testShortcutLeavesFileMenuAloneUntilKeysAreReleased() {
    var shortcut = QuickToolsShortcut()
    let keys: NSEvent.ModifierFlags = [.option, .command]
    XCTAssertNil(shortcut.action(for: keys, mouseDown: false, visibleMenu: .image))
    XCTAssertNil(shortcut.action(for: keys, mouseDown: false, visibleMenu: nil))
    XCTAssertNil(shortcut.action(for: [], mouseDown: false, visibleMenu: nil))
    XCTAssertEqual(shortcut.action(for: keys, mouseDown: false, visibleMenu: nil), .open)
  }

  @MainActor
  func testTopEdgeAndStackedScreens() throws {
    let upper = NSRect(x: 0, y: 0, width: 2560, height: 1440)
    let lower = NSRect(x: 448, y: -982, width: 1512, height: 982)
    let screens = [(upper, upper.insetBy(dx: 0, dy: 32)), (lower, lower.insetBy(dx: 0, dy: 40))]
    let cases = [
      (NSPoint(x: 925, y: 1440), 0), (NSPoint(x: 925, y: 0), 1),
      (NSPoint(x: 1959, y: -981), 1), (NSPoint(x: 0, y: 20), 0),
    ]
    for (point, screen) in cases {
      let origin = try XCTUnwrap(Dial.origin(at: point, screens: screens))
      XCTAssertTrue(screens[screen].1.contains(NSRect(origin: origin, size: Dial.frameSize)))
    }
  }

  @MainActor
  func testRepeatJPEGDropAndCancelInCenter() throws {
    _ = NSApplication.shared
    let manager = FileManager.default
    let folder = URL(fileURLWithPath: manager.currentDirectoryPath)
      .appendingPathComponent(UUID().uuidString)
    try manager.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? manager.removeItem(at: folder) }
    let source = folder.appendingPathComponent("Sample.png")
    let image = NSImage(size: NSSize(width: 20, height: 20), flipped: false) { rect in
      NSColor.blue.setFill()
      rect.fill()
      return true
    }
    let bitmap = try XCTUnwrap(NSBitmapImageRep(data: try XCTUnwrap(image.tiffRepresentation)))
    let original = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    try original.write(to: source)

    let ring = Ring([source])
    let jpeg = try XCTUnwrap(ring.tools.firstIndex(of: .jpeg))
    let target = DialSector(ring: ring, index: jpeg).labelOffset
    var results: [URL] = []
    let dial = Dial(ring) { tool in
      XCTAssertEqual(tool, .jpeg)
      do { results += try ring.process(tool) }
      catch { XCTFail("JPEG export failed") }
    }
    let panel = NSPanel(contentRect: dial.bounds, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    panel.contentView = dial
    let center = NSPoint(x: dial.bounds.midX, y: dial.bounds.midY)
    for cancel in [false, false, true] {
      let drag = FileDrag()
      defer { drag.draggingPasteboard.releaseGlobally() }
      XCTAssertTrue(drag.draggingPasteboard.writeObjects([source as NSURL]))
      drag.draggingLocation = dial.convert(center, to: nil)
      XCTAssertEqual(dial.draggingEntered(drag), [])
      let button = NSPoint(x: center.x + target.width, y: center.y + target.height)
      drag.draggingLocation = dial.convert(button, to: nil)
      XCTAssertEqual(dial.draggingUpdated(drag), .copy)
      XCTAssertEqual(dial.selected, jpeg)
      if cancel { drag.draggingLocation = dial.convert(center, to: nil) }
      XCTAssertEqual(dial.performDragOperation(drag), !cancel)
      dial.draggingEnded(drag)
      XCTAssertNil(dial.selected)
    }

    XCTAssertEqual(results.map(\.lastPathComponent), ["Sample JPEG.jpg", "Sample JPEG 2.jpg"])
    for result in results {
      let decoded = try XCTUnwrap(NSBitmapImageRep(data: Data(contentsOf: result)))
      XCTAssertEqual(decoded.pixelsWide, bitmap.pixelsWide)
      XCTAssertEqual(decoded.pixelsHigh, bitmap.pixelsHigh)
    }
    XCTAssertEqual(try Data(contentsOf: source), original)
    XCTAssertEqual(try manager.contentsOfDirectory(atPath: folder.path).count, 3)
  }

  @MainActor
  func testFileDropValidatesLocationSourceAndFiles() throws {
    _ = NSApplication.shared
    let file = URL(fileURLWithPath: "sample.png").absoluteURL
    let ring = Ring([file])
    var actions: [Tool] = []
    let dial = Dial(ring) { actions.append($0) }
    let panel = NSPanel(contentRect: dial.bounds, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    panel.contentView = dial
    let drag = FileDrag()
    defer { drag.draggingPasteboard.releaseGlobally() }
    XCTAssertTrue(drag.draggingPasteboard.writeObjects([file as NSURL]))
    let center = NSPoint(x: dial.bounds.midX, y: dial.bounds.midY)
    drag.draggingLocation = dial.convert(center, to: nil)
    XCTAssertEqual(dial.draggingEntered(drag), [])
    XCTAssertFalse(dial.performDragOperation(drag))

    let index = try XCTUnwrap(ring.tools.firstIndex(of: .airDrop))
    let offset = DialSector(ring: ring, index: index).labelOffset
    let point = NSPoint(x: center.x + offset.width, y: center.y + offset.height)
    drag.draggingLocation = dial.convert(point, to: nil)
    drag.draggingSourceOperationMask = .move
    XCTAssertEqual(dial.draggingUpdated(drag), [])
    XCTAssertFalse(dial.performDragOperation(drag))
    drag.draggingSourceOperationMask = .copy
    XCTAssertEqual(dial.draggingUpdated(drag), .copy)
    XCTAssertEqual(dial.selected, index)
    XCTAssertTrue(actions.isEmpty)
    XCTAssertTrue(dial.performDragOperation(drag))
    XCTAssertEqual(actions, [.airDrop])

    drag.draggingPasteboard.clearContents()
    XCTAssertTrue(drag.draggingPasteboard.writeObjects([file.appendingPathExtension("pdf") as NSURL]))
    XCTAssertEqual(dial.draggingUpdated(drag), [])
    XCTAssertEqual(dial.draggingEntered(drag), [])
    XCTAssertEqual(dial.draggingUpdated(drag), [])
    XCTAssertFalse(dial.performDragOperation(drag))
    XCTAssertNil(dial.selected)
    dial.draggingEnded(drag)
    XCTAssertNil(dial.selected)
    XCTAssertEqual(actions, [.airDrop])
  }
}

private final class FileDrag: NSObject, NSDraggingInfo {
  let draggingPasteboard = NSPasteboard.withUniqueName()
  var draggingLocation = NSPoint.zero
  var draggingSourceOperationMask: NSDragOperation = .copy
  var draggingDestinationWindow: NSWindow? { nil }
  var draggingSource: Any? { nil }
  var draggingSequenceNumber: Int { 1 }
  var draggedImageLocation: NSPoint { .zero }
  var draggedImage: NSImage? { nil }
  var draggingFormation: NSDraggingFormation = .default
  var animatesToDestination = false
  var numberOfValidItemsForDrop = 1
  var springLoadingHighlight: NSSpringLoadingHighlight { .none }

  func resetSpringLoading() {}
  func slideDraggedImage(to screenPoint: NSPoint) {}
  func enumerateDraggingItems(
    options: NSDraggingItemEnumerationOptions = [], for view: NSView?, classes: [AnyClass],
    searchOptions: [NSPasteboard.ReadingOptionKey: Any] = [:],
    using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
  ) {}
}
#endif
