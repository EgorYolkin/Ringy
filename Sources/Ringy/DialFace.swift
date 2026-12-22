#if os(macOS)
import RingCore
import SwiftUI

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
    case .airDrop: "square.and.arrow.up"
    case .awake: "bolt.fill"
    case .clipboard: "list.clipboard"
    case .time: "clock"
    case .home: "house"
    }
  }
}

struct DialFace: View {
  private static let airDropIcon = NSSharingService(named: .sendViaAirDrop)?.image
  private let ring: Ring
  private let hub: (title: String, detail: String)
  private let fileIcon: NSImage?
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let targets: [DialTarget]
  var selected: Int?

  init(ring: Ring) {
    self.ring = ring
    targets = ring.tools.indices.map { DialTarget(ring: ring, index: $0) }
    hub = ring.hub(shortcut: "⌥ ⌘")
    fileIcon = ring.files.count == 1 ? NSWorkspace.shared.icon(forFile: ring.files[0].path) : nil
  }

  var body: some View {
    #if compiler(>=6.2)
    if #available(macOS 26.0, *) {
      GlassEffectContainer(spacing: 12) { items }
        .shadow(color: .black.opacity(0.25), radius: 8, y: 5)
    } else {
      items
    }
    #else
    items
    #endif
  }

  private var items: some View {
    ZStack {
      ForEach(ring.tools.indices, id: \.self) { index in
        action(at: index)
      }
      hubLabel
        .frame(width: 136)
        .frame(width: 170, height: 170)
        .modifier(DialSurface())
        .accessibilityElement(children: .combine)
    }
  }

  private func action(at index: Int) -> some View {
    let target = targets[index]
    let active = selected == index
    let tool = ring.tools[index]
    return VStack(spacing: 4) {
      Group {
        if tool == .airDrop, let icon = Self.airDropIcon {
          Image(nsImage: icon)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: 36, height: 36)
            .shadow(color: .black.opacity(active ? 0.3 : 0), radius: 2, y: 1)
        } else {
          Image(systemName: tool.symbol)
            .font(.system(size: target.compact ? 22 : 26, weight: active ? .semibold : .regular))
        }
      }
      .frame(height: target.compact ? 28 : 32)
      Text(tool.rawValue)
        .font(.system(size: target.compact ? 13 : 15, weight: active ? .semibold : .medium))
        .lineLimit(1)
    }
    .frame(width: target.diameter, height: target.diameter)
    .modifier(DialSurface(selected: active))
    .offset(target.offset)
    .animation(reduceMotion ? nil : .spring(duration: 0.29, bounce: 0.25)) { view in
      view.offset(active && !reduceMotion ? target.lift : .zero)
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel(tool.rawValue)
    .accessibilityAddTraits(active ? .isSelected : [])
  }

  private var hubLabel: some View {
    VStack(spacing: 4) {
      if ring.files.isEmpty {
        Text(hub.detail)
          .font(.system(size: 29))
      } else if let fileIcon {
        Image(nsImage: fileIcon)
          .resizable()
          .interpolation(.high)
          .scaledToFit()
          .frame(width: 56, height: 56)
      } else {
        Image(systemName: "doc.on.doc")
          .font(.system(size: 32))
      }
      Text(hub.title)
        .font(.system(size: 15, weight: .semibold))
        .lineLimit(2)
        .multilineTextAlignment(.center)
        .truncationMode(.middle)
      if !ring.files.isEmpty {
        Text(hub.detail)
          .font(.system(size: 13, weight: .medium))
          .lineLimit(1)
      }
    }
  }
}

private struct DialSurface: ViewModifier {
  var selected = false
  @Environment(\.self) private var environment

  func body(content: Content) -> some View {
    let colors = DialSelection(accent: Color.accentColor.resolve(in: environment))
    let label = content
      .foregroundStyle(selected ? colors.foreground : Color.primary)
      // The panel never becomes key while dragging. macOS desaturates a glass tint in this case.
      .background(selected ? colors.background : Color.clear, in: Circle())
    if environment.accessibilityReduceTransparency || environment.colorSchemeContrast == .increased {
      label
        .background(Color(nsColor: .windowBackgroundColor), in: Circle())
        .overlay(Circle().stroke(.primary, lineWidth: selected ? 2 : 1))
    } else {
      #if compiler(>=6.2)
      if #available(macOS 26.0, *) {
        label.glassEffect(.regular.interactive(), in: Circle())
      } else {
        label.background(.regularMaterial, in: Circle())
      }
      #else
      label.background(.regularMaterial, in: Circle())
      #endif
    }
  }
}

/// Preserve bright accent colors with dark labels. Keep white labels legible on midtones.
struct DialSelection {
  let background: Color
  let foreground: Color

  init(accent: Color.Resolved) {
    let luminance = 0.2126 * accent.linearRed + 0.7152 * accent.linearGreen
      + 0.0722 * accent.linearBlue
    if luminance > 0.3 {
      background = Color(accent)
      foreground = .black
    } else {
      let scale = luminance > 0.17 ? 0.17 / luminance : 1
      background = Color(.sRGBLinear, red: Double(accent.linearRed * scale),
        green: Double(accent.linearGreen * scale), blue: Double(accent.linearBlue * scale))
      foreground = .white
    }
  }
}
#endif
