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
  private let hitAreas: [Path]
  let ring: Ring
  private let run: (Tool) -> Void
  private var dragChange: Int?
  private var isDismissing: Bool { face.rootView.isDismissing }
  private(set) var selected: Int? {
    didSet {
      if selected != oldValue { face.rootView.selected = selected }
    }
  }

  override var isFlipped: Bool { true }

  init(_ ring: Ring, run: @escaping (Tool) -> Void) {
    self.ring = ring
    self.run = run
    let frame = NSRect(origin: .zero, size: Self.frameSize)
    let content = DialFace(ring: ring)
    face = NSHostingView(rootView: content)
    hitAreas = content.targets.map { $0.path(in: frame) }
    super.init(frame: frame)
    face.frame = bounds
    face.autoresizingMask = [.width, .height]
    addSubview(face)
    if !ring.files.isEmpty { registerForDraggedTypes([.fileURL]) }
  }

  required init?(coder: NSCoder) { nil }

  static func active(in panel: NSPanel) -> Dial? {
    guard panel.isVisible, let dial = panel.contentView as? Dial, !dial.isDismissing else {
      return nil
    }
    return dial
  }

  func present(in panel: NSPanel) {
    panel.animationBehavior = .none
    panel.contentView = self
    panel.ignoresMouseEvents = false
    if !panel.isVisible { panel.alphaValue = 0 }
    panel.orderFrontRegardless()
    fade(panel, to: 1)
  }

  func dismiss() {
    guard let window, window.isVisible, !isDismissing else { return }
    // Let the next click or shortcut through as soon as the menu starts closing.
    window.ignoresMouseEvents = true
    face.rootView.isDismissing = true
    fade(window, to: 0) { [weak self, weak window] in
      // A new dial can take over this panel before the fade finishes.
      guard let self, let window, window.contentView === self else { return }
      window.orderOut(nil)
    }
  }

  private func fade(_ window: NSWindow, to opacity: CGFloat, completion: (() -> Void)? = nil) {
    if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      window.alphaValue = opacity
      completion?()
      return
    }

    NSAnimationContext.runAnimationGroup { context in
      context.duration = isDismissing ? 0.18 : 0.23
      context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
      window.animator().alphaValue = opacity
    } completionHandler: { completion?() }
  }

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
    // The highlighted sector moves outwards. Keep its original footprint active too.
    if let selected, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      let lift = face.rootView.targets[selected].lift
      let original = NSPoint(x: point.x - lift.width, y: point.y - lift.height)
      if hitAreas[selected].contains(original) { return }
    }
    selected = hitAreas.firstIndex { $0.contains(point) }
  }

  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    let board = sender.draggingPasteboard
    dragChange = draggedFiles(board) == ring.files ? board.changeCount : nil
    return draggingUpdated(sender)
  }

  override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
    guard !isDismissing, !ring.files.isEmpty, dragChange == sender.draggingPasteboard.changeCount,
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
    dismiss()
  }

  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    guard draggingUpdated(sender) == .copy, let selected,
      draggedFiles(sender.draggingPasteboard) == ring.files else { return false }
    dismiss()
    run(ring.tools[selected])
    return true
  }

  override func mouseDown(with event: NSEvent) {
    guard !isDismissing else { return }
    hover(convert(event.locationInWindow, from: nil))
    dismiss()
    if ring.files.isEmpty, let selected { run(ring.tools[selected]) }
  }
}
#endif
