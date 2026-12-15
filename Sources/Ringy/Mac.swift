#if os(macOS)
import AppKit
import RingCore

private func draggedFiles(_ board: NSPasteboard) -> [URL] {
  let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
    as? [URL] ?? []
  return files.map { URL(fileURLWithPath: $0.path) }
}

extension Tool {
  var symbol: String {
    switch self {
    case .jpeg: "arrow.left.arrow.right"
    case .png: "photo"
    case .compress: "arrow.down.circle"
    case .resize: "arrow.down.right.and.arrow.up.left"
    case .pdfImage: "photo.on.rectangle"
    case .text: "doc.text"
    case .merge: "doc.on.doc"
    case .split: "scissors"
    case .compact: "arrow.down.doc"
    case .mp4: "film"
    case .mute: "speaker.slash"
    case .audio: "music.note"
    case .trim: "timeline.selection"
    case .path: "link"
    case .name: "character.cursor.ibeam"
    case .duplicate: "plus.square.on.square"
    case .reveal: "folder"
    case .awake: "bolt.fill"
    case .clipboard: "list.clipboard"
    case .time: "clock"
    case .home: "house"
    }
  }
}

final class Dial: NSView {
  static let frameSize = NSSize(width: 544, height: 444)
  private let hub: (title: String, detail: String)
  let ring: Ring
  let run: (Tool) -> Void
  var selected: Int? { didSet { if oldValue != selected { needsDisplay = true } } }
  override var isFlipped: Bool { true }

  init(_ ring: Ring, run: @escaping (Tool) -> Void) {
    self.ring = ring
    self.run = run
    hub = ring.hub(shortcut: "⌥⌘")
    super.init(frame: NSRect(origin: .zero, size: Self.frameSize))
    if !ring.files.isEmpty { registerForDraggedTypes([.fileURL]) }
  }

  required init?(coder: NSCoder) { nil }

  override func draw(_ dirtyRect: NSRect) {
    let center = NSPoint(x: bounds.midX, y: bounds.midY)
    func circle(_ radius: CGFloat) -> NSBezierPath {
      NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius,
        width: 2 * radius, height: 2 * radius))
    }
    func label(_ text: String, at point: NSPoint, size: CGFloat, weight: NSFont.Weight,
      color: NSColor, width: CGFloat = 110) {
      let style = NSMutableParagraphStyle()
      style.alignment = .center
      style.lineBreakMode = .byTruncatingMiddle
      let base = NSFont.systemFont(ofSize: size, weight: weight)
      let font = base.fontDescriptor.withDesign(.rounded).flatMap {
        NSFont(descriptor: $0, size: size)
      } ?? base
      let height = ceil(font.ascender - font.descender + font.leading)
      (text as NSString).draw(in: NSRect(x: point.x - width / 2, y: point.y - height / 2,
        width: width, height: height + 2), withAttributes: [.font: font,
          .foregroundColor: color, .paragraphStyle: style])
    }
    NSColor(white: 0.065, alpha: 1).setFill()
    circle(174).fill()
    let step = 360 / Double(ring.tools.count)
    let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    let secondary = NSColor(white: dark ? 0.8 : 0.39, alpha: 1)
    let lavender = NSColor(srgbRed: 0.81, green: 0.74, blue: 0.98, alpha: 1)
    let plum = NSColor(srgbRed: 0.25, green: 0.16, blue: 0.4, alpha: 1)
    let pearl = NSColor(srgbRed: 0.9, green: 0.89, blue: 0.94, alpha: 1)
    for (index, tool) in ring.tools.enumerated() {
      let angle = ring.angle(at: index)
      let active = selected == index
      let arc = NSBezierPath()
      arc.appendArc(withCenter: center, radius: 124, startAngle: angle - step / 2 + 0.45,
        endAngle: angle + step / 2 - 0.45)
      arc.lineWidth = 100
      (active ? lavender : NSColor(white: 0.17, alpha: 1)).setStroke()
      arc.stroke()
      let dx = cos(angle * .pi / 180), dy = sin(angle * .pi / 180)
      let config = NSImage.SymbolConfiguration(pointSize: 26, weight: active ? .bold : .semibold)
        .applying(.init(paletteColors: [active ? plum : pearl]))
      if let image = NSImage(systemSymbolName: tool.symbol, accessibilityDescription: tool.rawValue)?
        .withSymbolConfiguration(config) {
        let origin = NSPoint(x: center.x + 124 * dx - image.size.width / 2,
          y: center.y + 124 * dy - image.size.height / 2)
        image.draw(in: NSRect(origin: origin, size: image.size), from: .zero,
          operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
      }
      let x = center.x + 202 * dx + (abs(dx) > 0.55 ? 24 * dx : 0)
      NSGraphicsContext.saveGraphicsState()
      let halo = NSShadow()
      halo.shadowColor = .textBackgroundColor
      halo.shadowBlurRadius = 3
      halo.shadowOffset = .zero
      halo.set()
      label(tool.rawValue, at: NSPoint(x: x, y: center.y + 208 * dy), size: 16,
        weight: active ? .bold : .medium, color: active ? .labelColor : secondary)
      NSGraphicsContext.restoreGraphicsState()
    }
    let disc = circle(74)
    NSColor(white: 0.095, alpha: 1).setFill()
    disc.fill()
    NSColor(white: 0.3, alpha: 1).setStroke()
    disc.lineWidth = 2
    disc.stroke()
    label(hub.title, at: NSPoint(x: center.x, y: center.y - 14), size: 14,
      weight: .regular, color: NSColor(white: 0.7, alpha: 1), width: 128)
    label(hub.detail, at: NSPoint(x: center.x, y: center.y + 12), size: 20,
      weight: .semibold, color: .white, width: 132)
  }

  func hover(_ point: NSPoint) {
    selected = ring.sector(x: point.x - bounds.midX, y: point.y - bounds.midY)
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
  private let panel = NSPanel(contentRect: NSRect(origin: .zero, size: Dial.frameSize),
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
    let size = Dial.frameSize
    panel.setFrameOrigin(NSPoint(x: max(rect.minX, min(point.x - size.width / 2, rect.maxX - size.width)),
      y: max(rect.minY, min(point.y - size.height / 2, rect.maxY - size.height))))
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
