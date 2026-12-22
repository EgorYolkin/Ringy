#if os(macOS)
import AppKit
import RingCore
import SwiftUI

func draggedFiles(_ board: NSPasteboard) -> [URL] {
  let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
    as? [URL] ?? []
  return files.map { URL(fileURLWithPath: $0.path) }
}

final class Dial: NSView {
  static let frameSize = NSSize(width: 456, height: 456)
  private let face: NSHostingView<DialFace>
  let ring: Ring
  private let run: (Tool) -> Void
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

  // The host draws the entire menu. AppKit routes clicks and file drops to this view.
  override func hitTest(_ point: NSPoint) -> NSView? {
    super.hitTest(point) == nil ? nil : self
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  func hover(_ point: NSPoint) {
    let radii = DialSector.radii
    let reach = radii.lowerBound...(radii.upperBound + DialSector.liftDistance)
    guard let index = ring.sector(
      x: point.x - bounds.midX, y: point.y - bounds.midY, radii: reach)
    else {
      selected = nil
      return
    }

    let sector = DialSector(ring: ring, index: index)
    let path = sector.path(in: bounds)
    // Keep the original target stable while the highlighted glass moves outward.
    let unlifted = NSPoint(x: point.x - sector.lift.width, y: point.y - sector.lift.height)
    let onLiftedEdge = selected == index
      && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
      && path.contains(unlifted)
    selected = path.contains(point) || onLiftedEdge ? index : nil
  }

  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    draggingUpdated(sender)
  }

  override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
    hover(convert(sender.draggingLocation, from: nil))
    return selected == nil ? [] : .copy
  }

  override func draggingExited(_ sender: NSDraggingInfo?) { selected = nil }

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
