#if os(macOS)
import AppKit
import RingCore
import SwiftUI

func draggedFiles(_ board: NSPasteboard) -> [URL] {
  let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
    as? [URL] ?? []
  return files.map { URL(fileURLWithPath: $0.path) }
}

/// Shared by the SwiftUI circles and AppKit's hit testing, in flipped coordinates.
struct DialTarget {
  let offset: CGSize
  let lift: CGSize
  let diameter: CGFloat
  var compact: Bool { diameter < 110 }

  init(ring: Ring, index: Int) {
    let angle = ring.angle(at: index) * .pi / 180
    let radius = 145.0
    // Leave five points between adjacent hit areas even when the glass joins them.
    let chord = 2 * radius * sin(.pi / Double(max(2, ring.tools.count)))
    diameter = min(113, (chord - 5).rounded())
    offset = CGSize(width: radius * cos(angle), height: radius * sin(angle))
    lift = CGSize(width: 10 * cos(angle), height: 10 * sin(angle))
  }

  func contains(_ point: NSPoint, lifted: Bool) -> Bool {
    let x = point.x - offset.width
    let y = point.y - offset.height
    // Keep the original target active while the highlighted button moves outward.
    return hypot(x, y) <= diameter / 2
      || (lifted && hypot(x - lift.width, y - lift.height) <= diameter / 2)
  }
}

final class Dial: NSView {
  static let frameSize = NSSize(width: 456, height: 456)
  private let face: NSHostingView<DialFace>
  let ring: Ring
  private let run: (Tool) -> Void
  private var dragChange: Int?
  private(set) var selected: Int? {
    didSet {
      if selected != oldValue { face.rootView.selected = selected }
    }
  }

  override var isFlipped: Bool { true }

  init(_ ring: Ring, run: @escaping (Tool) -> Void) {
    self.ring = ring
    self.run = run
    face = NSHostingView(rootView: DialFace(ring: ring))
    super.init(frame: NSRect(origin: .zero, size: Self.frameSize))
    face.frame = bounds
    face.autoresizingMask = [.width, .height]
    addSubview(face)
    if !ring.files.isEmpty { registerForDraggedTypes([.fileURL]) }
  }

  required init?(coder: NSCoder) { nil }

  static func origin(
    at point: NSPoint, screens: [(frame: NSRect, visible: NSRect)]
  ) -> NSPoint? {
    // Screen coordinates are unflipped. The top edge belongs to the screen below it.
    guard let screen = screens.first(where: { NSMouseInRect(point, $0.frame, false) })
      ?? screens.first(where: { $0.frame.contains(point) }) else { return nil }

    let rect = screen.visible
    return NSPoint(
      x: max(rect.minX, min(point.x - frameSize.width / 2, rect.maxX - frameSize.width)),
      y: max(rect.minY, min(point.y - frameSize.height / 2, rect.maxY - frameSize.height)))
  }

  // The host draws the entire menu. AppKit routes clicks and file drops to this view.
  override func hitTest(_ point: NSPoint) -> NSView? {
    super.hitTest(point) == nil ? nil : self
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  func hover(_ point: NSPoint) {
    let offset = NSPoint(x: point.x - bounds.midX, y: point.y - bounds.midY)
    let targets = face.rootView.targets
    if let selected, targets[selected].contains(offset,
      lifted: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion) {
      return
    }
    selected = targets.firstIndex { $0.contains(offset, lifted: false) }
  }

  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    let board = sender.draggingPasteboard
    dragChange = draggedFiles(board) == ring.files ? board.changeCount : nil
    return draggingUpdated(sender)
  }

  override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
    guard !ring.files.isEmpty, dragChange == sender.draggingPasteboard.changeCount,
      sender.draggingSourceOperationMask.contains(.copy) else {
      selected = nil
      return []
    }

    hover(convert(sender.draggingLocation, from: nil))
    return selected == nil ? [] : .copy
  }

  override func draggingExited(_ sender: NSDraggingInfo?) {
    dragChange = nil
    selected = nil
  }

  override func draggingEnded(_ sender: NSDraggingInfo) {
    dragChange = nil
    selected = nil
    window?.orderOut(nil)
  }

  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    guard draggingUpdated(sender) == .copy, let selected,
      draggedFiles(sender.draggingPasteboard) == ring.files else { return false }
    run(ring.tools[selected])
    return true
  }

  override func mouseDown(with event: NSEvent) {
    hover(convert(event.locationInWindow, from: nil))
    if ring.files.isEmpty, let selected { run(ring.tools[selected]) }
    else { window?.orderOut(nil) }
  }
}
#endif
