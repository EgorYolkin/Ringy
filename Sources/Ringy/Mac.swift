#if os(macOS)
import AppKit
import RingCore

private func draggedFiles(_ board: NSPasteboard) -> [URL] {
  let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
    as? [URL] ?? []
  return files.map { URL(fileURLWithPath: $0.path) }
}

final class Dial: NSView {
  let ring: Ring
  let run: (Tool) -> Void
  var selected: Int? { didSet { if oldValue != selected { needsDisplay = true } } }
  override var isFlipped: Bool { true }

  init(_ ring: Ring, run: @escaping (Tool) -> Void) {
    self.ring = ring
    self.run = run
    super.init(frame: NSRect(x: 0, y: 0, width: 360, height: 360))
    if !ring.files.isEmpty { registerForDraggedTypes([.fileURL]) }
  }

  required init?(coder: NSCoder) { nil }

  override func draw(_ dirtyRect: NSRect) {
    func label(_ text: String, _ point: NSPoint, active: Bool = false) {
      let style = NSMutableParagraphStyle()
      style.alignment = .center
      style.lineBreakMode = .byTruncatingMiddle
      (text as NSString).draw(in: NSRect(x: point.x - 55, y: point.y - 9, width: 110, height: 19),
        withAttributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold),
          .foregroundColor: active ? NSColor.black : NSColor.white, .paragraphStyle: style])
    }
    NSColor(calibratedWhite: 0.08, alpha: 0.96).setFill()
    NSBezierPath(ovalIn: bounds.insetBy(dx: 4, dy: 4)).fill()
    let center = NSPoint(x: 180, y: 180)
    let step = 360 / Double(ring.tools.count)
    for (index, tool) in ring.tools.enumerated() {
      let angle = Double(index) * step - 90
      let arc = NSBezierPath()
      arc.appendArc(withCenter: center, radius: 119, startAngle: angle - step / 2 + 1,
        endAngle: angle + step / 2 - 1)
      arc.lineWidth = 108
      let active = selected == index
      (active ? NSColor.systemMint : NSColor(calibratedWhite: 0.18, alpha: 1)).setStroke()
      arc.stroke()
      let radians = angle * .pi / 180
      label(tool.rawValue, NSPoint(x: 180 + 119 * cos(radians), y: 180 + 119 * sin(radians)),
        active: active)
    }
    label(selected.map { ring.tools[$0].rawValue } ?? ring.kind.rawValue, NSPoint(x: 180, y: 170))
    let detail = ring.files.count == 1 ? ring.files[0].lastPathComponent : "\(ring.files.count) files"
    label(ring.files.isEmpty ? "⌥ ⌘" : detail, NSPoint(x: 180, y: 191))
  }

  func hover(_ point: NSPoint) {
    selected = ring.sector(x: point.x - 180, y: point.y - 180)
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

@main
final class MacApp: NSObject, NSApplicationDelegate {
  static func main() {
    let app = NSApplication.shared
    let delegate = MacApp()
    app.setActivationPolicy(.accessory)
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
  }

  private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 360),
    styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
  private var previous = NSPasteboard(name: .drag).changeCount
  private var chord = false
  private var awake: NSObjectProtocol?
  private var generation = 0
  private let queue = DispatchQueue(label: "Ringy.Export")

  func applicationDidFinishLaunching(_ notification: Notification) {
    status.button?.title = "◎ Ringy"
    status.button?.toolTip = "Drag a file + Option · Quick Tools: Option + Command"
    let menu = NSMenu()
    menu.addItem(withTitle: "Quick Tools", action: #selector(quick), keyEquivalent: "").target = self
    menu.addItem(withTitle: "Quit Ringy", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    status.menu = menu
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.level = .popUpMenu
    panel.hidesOnDeactivate = false
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    let timer = Timer(timeInterval: 0.04, repeats: true) { [weak self] _ in self?.poll() }
    RunLoop.main.add(timer, forMode: .common)
    if CommandLine.arguments.contains("--preview") {
      quick()
      panel.displayIfNeeded()
      NSLog("Quick Tools: visible=%d, frame=%@", panel.isVisible, NSStringFromRect(panel.frame))
    }
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    quick()
    return true
  }

  @objc private func quick() { show(Ring([])) }

  private func poll() {
    let board = NSPasteboard(name: .drag)
    let down = NSEvent.pressedMouseButtons & 1 != 0
    let flags = NSEvent.modifierFlags
    let keys = flags.contains([.option, .command]) && !down
    defer { chord = keys }
    if keys && !chord { quick() }
    if !down { previous = board.changeCount }
    if panel.isVisible, let dial = panel.contentView as? Dial {
      let point = dial.convert(panel.mouseLocationOutsideOfEventStream, from: nil)
      if dial.ring.files.isEmpty {
        dial.hover(point)
        if down && !dial.bounds.contains(point) { panel.orderOut(nil) }
      } else if !down {
        let token = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
          if self?.generation == token { self?.panel.orderOut(nil) }
        }
      }
    }
    guard down, flags.contains(.option), previous != board.changeCount else { return }
    let files = draggedFiles(board)
    guard !files.isEmpty else { return }
    previous = board.changeCount
    show(Ring(files))
  }

  private func show(_ ring: Ring) {
    generation += 1
    let point = NSEvent.mouseLocation
    guard let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) else { return }
    let rect = screen.visibleFrame
    panel.setFrameOrigin(NSPoint(x: max(rect.minX, min(point.x - 180, rect.maxX - 360)),
      y: max(rect.minY, min(point.y - 180, rect.maxY - 360))))
    panel.contentView = Dial(ring) { [weak self] tool in
      self?.panel.orderOut(nil)
      DispatchQueue.main.async { self?.execute(tool, ring: ring) }
    }
    panel.orderFrontRegardless()
  }

  private func report(_ message: String) {
    let alert = NSAlert()
    alert.messageText = "Ringy"
    alert.informativeText = message
    NSApp.activate(ignoringOtherApps: true)
    alert.runModal()
  }

  private func execute(_ tool: Tool, ring: Ring) {
    func copy(_ text: String) {
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(text, forType: .string)
    }
    if let text = ring.selectionText(tool) { copy(text); return }
    switch tool {
    case .awake:
      if let awake {
        ProcessInfo.processInfo.endActivity(awake)
        self.awake = nil
      } else {
        awake = ProcessInfo.processInfo.beginActivity(options: .idleSystemSleepDisabled,
          reason: "Ringy Keep Awake")
      }
      status.button?.title = awake == nil ? "◎ Ringy" : "◎ Awake"
    case .clipboard: report(NSPasteboard.general.string(forType: .string) ?? "No text")
    case .home: NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser)
    case .reveal: NSWorkspace.shared.activateFileViewerSelecting(ring.files)
    default:
      status.button?.title = "◎ Working…"
      queue.async {
        do {
          if tool == .text, let file = ring.files.first {
            guard let text = try document(file).string, !text.isEmpty else {
              throw ProcessingError("No PDF text")
            }
            DispatchQueue.main.async { copy(text) }
          } else {
            let results = try ring.process(tool)
            DispatchQueue.main.async { NSWorkspace.shared.activateFileViewerSelecting(results) }
          }
        } catch { DispatchQueue.main.async { self.report(error.localizedDescription) } }
        DispatchQueue.main.async { self.status.button?.title = self.awake == nil ? "◎ Ringy" : "◎ Awake" }
      }
    }
  }
}
#endif
