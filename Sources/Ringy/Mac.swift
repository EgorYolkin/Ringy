#if os(macOS)
import AppKit
import RingCore

struct QuickToolsShortcut {
  enum Action { case open, close }

  private var held = false

  mutating func triggered(by flags: NSEvent.ModifierFlags, mouseDown: Bool) -> Bool {
    let chord = flags.contains([.option, .command])
    // Releasing the mouse after a click or drag is not another keyboard shortcut.
    defer { held = chord }
    return chord && !held && !mouseDown && flags.isDisjoint(with: [.shift, .control, .function])
  }

  mutating func action(
    for flags: NSEvent.ModifierFlags, mouseDown: Bool, visibleMenu: Ring.Kind?
  ) -> Action? {
    guard triggered(by: flags, mouseDown: mouseDown) else { return nil }
    switch visibleMenu {
    case nil: return .open
    case .utilities: return .close
    default: return nil
    }
  }
}

struct MenuStatus {
  var pendingExports = 0
  var wakeActivity: NSObjectProtocol?

  var title: String {
    if pendingExports > 0 { return "Working…" }
    return wakeActivity == nil ? "Ringy" : "Awake"
  }

  var symbol: String {
    if pendingExports > 0 { return "hourglass" }
    return wakeActivity == nil ? "circle.hexagongrid" : "bolt.fill"
  }
}

@main
final class MacApp: NSObject, NSApplicationDelegate, NSSharingServiceDelegate {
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
  private var shortcut = QuickToolsShortcut()
  private var menuStatus = MenuStatus() {
    didSet { updateStatus() }
  }
  private lazy var airDrop = NSSharingService(named: .sendViaAirDrop)
  private var sharing = false
  private var releaseTime: TimeInterval?
  private let queue = DispatchQueue(label: "Ringy.Export")

  private func updateStatus() {
    status.button?.title = menuStatus.title
    status.button?.image = NSImage(systemSymbolName: menuStatus.symbol, accessibilityDescription: nil)
    status.button?.imagePosition = .imageLeading
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    updateStatus()
    status.button?.toolTip = "Drag a file + Option · Toggle Quick Tools with Option + Command"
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
    if !down { previous = board.changeCount }
    let dial = panel.isVisible ? panel.contentView as? Dial : nil
    switch shortcut.action(for: flags, mouseDown: down, visibleMenu: dial?.ring.kind) {
    case .open:
      quick()
      return
    case .close:
      panel.orderOut(nil)
      return
    case nil: break
    }

    if let dial {
      let point = dial.convert(panel.mouseLocationOutsideOfEventStream, from: nil)
      if dial.ring.files.isEmpty {
        dial.hover(point)
        if down && !dial.bounds.contains(point) { panel.orderOut(nil) }
      } else if down {
        releaseTime = nil
      } else {
        // Give AppKit time to deliver the drop before hiding a cancelled drag.
        let now = ProcessInfo.processInfo.systemUptime
        if releaseTime == nil { releaseTime = now }
        if let releaseTime, now - releaseTime >= 0.15 { panel.orderOut(nil) }
      }
    }
    guard down, flags.contains(.option), previous != board.changeCount else { return }
    let files = draggedFiles(board)
    guard !files.isEmpty else { return }
    previous = board.changeCount
    var supported = Set(Tool.allCases)
    if airDrop?.canPerform(withItems: files) != true { supported.remove(.airDrop) }
    show(Ring(files, supported: supported))
  }

  private func show(_ ring: Ring) {
    guard !sharing else { return }

    let screens = NSScreen.screens.map { ($0.frame, $0.visibleFrame) }
    guard let origin = Dial.origin(at: NSEvent.mouseLocation, screens: screens) else { return }

    releaseTime = nil
    panel.setFrameOrigin(origin)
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

  func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
    sharing = false
  }

  func sharingService(
    _ sharingService: NSSharingService, didFailToShareItems items: [Any], error: Error
  ) {
    sharing = false
    guard (error as? CocoaError)?.code != .userCancelled else { return }

    report("AirDrop couldn’t share these items. Check availability and try again.")
  }

  private func execute(_ tool: Tool, ring: Ring) {
    func copy(_ text: String) {
      NSPasteboard.general.clearContents()
      if !NSPasteboard.general.setString(text, forType: .string) {
        report("Couldn’t copy the text to the clipboard.")
      }
    }
    if let text = ring.selectionText(tool) { copy(text); return }
    switch tool {
    case .awake:
      if let awake = menuStatus.wakeActivity {
        ProcessInfo.processInfo.endActivity(awake)
        menuStatus.wakeActivity = nil
      } else {
        menuStatus.wakeActivity = ProcessInfo.processInfo.beginActivity(
          options: .idleSystemSleepDisabled, reason: "Ringy Keep Awake")
      }
    case .clipboard: report(NSPasteboard.general.string(forType: .string) ?? "No text")
    case .home: NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser)
    case .reveal: NSWorkspace.shared.activateFileViewerSelecting(ring.files)
    case .airDrop:
      guard let airDrop, airDrop.canPerform(withItems: ring.files) else {
        report("AirDrop is unavailable for this selection.")
        return
      }

      sharing = true
      airDrop.delegate = self
      NSApp.activate()
      airDrop.perform(withItems: ring.files)
    default:
      menuStatus.pendingExports += 1
      queue.async {
        defer { DispatchQueue.main.async { self.menuStatus.pendingExports -= 1 } }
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
      }
    }
  }
}
#endif
