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

private extension Ring.Kind {
  var symbol: String {
    switch self {
    case .image: "photo.on.rectangle.angled"
    case .pdf: "doc.richtext"
    case .video: "film"
    case .audio: "waveform"
    case .files: "doc"
    case .utilities: "command"
    }
  }
}

struct DialFace: View {
  private static let airDropIcon = NSSharingService(named: .sendViaAirDrop)?.image
  private let ring: Ring
  private let hub: (title: String, detail: String)
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var appeared = false
  let targets: [DialSector]
  var selected: Int?
  var isDismissing = false

  init(ring: Ring) {
    self.ring = ring
    targets = ring.tools.indices.map { DialSector(ring: ring, index: $0) }
    hub = ring.hub(shortcut: "⌥ ⌘")
  }

  var body: some View {
    let expanded = appeared && !isDismissing
    return surface
      .scaleEffect(reduceMotion || expanded ? 1 : 0.95)
      .animation(reduceMotion ? nil : .smooth(duration: isDismissing ? 0.19 : 0.32), value: expanded)
      .onAppear { appeared = true }
  }

  @ViewBuilder
  private var surface: some View {
    #if compiler(>=6.2)
    if #available(macOS 26.0, *) {
      GlassEffectContainer(spacing: 9) { items }
        .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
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
        .frame(width: 134)
        .frame(width: 156, height: 156)
        .modifier(DialSurface(shape: Circle()))
        .accessibilityElement(children: .combine)
    }
  }

  private func action(at index: Int) -> some View {
    let sector = targets[index]
    let active = selected == index
    let tool = ring.tools[index]
    let compact = ring.tools.count > 6
    return VStack(spacing: 6) {
      Group {
        if tool == .airDrop, let icon = Self.airDropIcon {
          Image(nsImage: icon)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: active ? 42 : 38, height: active ? 42 : 38)
            .shadow(color: .black.opacity(active ? 0.3 : 0), radius: 2, y: 1)
        } else {
          Image(systemName: tool.symbol)
            .font(.system(size: (compact ? 25 : 29) + (active ? 3 : 0),
              weight: active ? .bold : .medium))
        }
      }
      .frame(height: compact ? 30 : 34)
      Text(tool.rawValue)
        .font(.system(size: compact ? 14 : 16, weight: active ? .bold : .semibold,
          design: .rounded))
        .lineLimit(1)
    }
    .contentTransition(.interpolate)
    .offset(sector.labelOffset)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .modifier(DialSurface(shape: sector, highlight: active ? 1 : 0))
    .animation(reduceMotion ? nil : .easeInOut(duration: 0.19), value: active)
    .animation(reduceMotion ? nil : .smooth(duration: 0.32)) { view in
      view.offset(active && !reduceMotion ? sector.lift : .zero)
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel(tool.rawValue)
    .accessibilityAddTraits(active ? .isSelected : [])
  }

  private var hubLabel: some View {
    VStack(spacing: 5) {
      if ring.files.isEmpty {
        Text(hub.detail)
          .font(.system(size: 28, weight: .medium))
        Text(hub.title)
          .font(.system(size: 17, weight: .semibold, design: .rounded))
      } else {
        Image(systemName: ring.files.first?.hasDirectoryPath == true ? "folder" : ring.kind.symbol)
          .font(.system(size: 23, weight: .medium))
          .padding(.bottom, 3)
        Text(hub.title)
          .font(.system(size: 15, weight: .semibold))
          .lineLimit(2)
          .multilineTextAlignment(.center)
          .truncationMode(.middle)
        Text(hub.detail)
          .font(.system(size: 14, weight: .medium, design: .rounded))
          .lineLimit(1)
      }
    }
  }
}

private struct DialSurface<S: Shape>: ViewModifier, Animatable {
  let shape: S
  var highlight: Double = 0
  @Environment(\.self) private var environment

  var animatableData: Double {
    get { highlight }
    set { highlight = newValue }
  }

  func body(content: Content) -> some View {
    let colors = DialSelection(accent: Color.accentColor.resolve(in: environment))
    // Switch the ink as the fill crosses over. Fading the text through gray loses contrast.
    let accentLabel = highlight >= (environment.colorScheme == .light ? 0.8 : 0.45)
    let label = content
      .foregroundStyle(accentLabel ? colors.foreground : Color.primary)
      // The panel never becomes key while dragging. macOS desaturates a glass tint in this case.
      .background(colors.background.opacity(highlight), in: shape)
    if environment.accessibilityReduceTransparency || environment.colorSchemeContrast == .increased {
      label
        .background(Color(nsColor: .windowBackgroundColor), in: shape)
        .overlay(shape.stroke(.primary, lineWidth: 1 + highlight))
    } else {
      translucent(label)
    }
  }

  @ViewBuilder
  private func translucent(_ content: some View) -> some View {
    #if compiler(>=6.2)
    if #available(macOS 26.0, *) {
      let backing = environment.colorScheme == .light
        ? Color.white.opacity(0.46) : Color.black.opacity(0.58)
      let edge = LinearGradient(
        colors: [.white.opacity(0.95), .white.opacity(0.27 + 0.35 * highlight),
          .white.opacity(0.12 + 0.28 * highlight), .white.opacity(0.68)],
        startPoint: .top, endPoint: .bottom)
      content
        .overlay(shape.stroke(edge, lineWidth: 1 + highlight))
        .glassEffect(.clear.interactive(), in: shape)
        .background(backing, in: shape)
    } else {
      material(content)
    }
    #else
    material(content)
    #endif
  }

  private func material(_ content: some View) -> some View {
    content
      .background(.regularMaterial, in: shape)
      .overlay(shape.stroke(.primary.opacity(0.25 * (1 - highlight)), lineWidth: 1))
      .overlay(shape.stroke(.white.opacity(highlight), lineWidth: 1 + highlight))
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

/// A rounded annular sector with a constant gap between adjacent tools.
struct DialSector: Shape {
  private static let radii = 88.0...196.0
  private static let liftDistance = 10.0
  private let angle: Double
  private let halfWidth: Double

  init(ring: Ring, index: Int) {
    angle = ring.angle(at: index) * .pi / 180
    halfWidth = .pi / Double(ring.tools.count)
  }

  var labelOffset: CGSize { offset((Self.radii.lowerBound + Self.radii.upperBound) / 2) }
  var lift: CGSize { offset(Self.liftDistance) }

  private func offset(_ radius: Double) -> CGSize {
    CGSize(width: radius * cos(angle), height: radius * sin(angle))
  }

  func path(in rect: CGRect) -> Path {
    let inner = Self.radii.lowerBound
    let outer = Self.radii.upperBound
    let start = angle - halfWidth
    let end = angle + halfWidth
    let corner = 20.0
    let halfGap = 2.5
    let center = CGPoint(x: rect.midX, y: rect.midY)
    // Each corner's center is one corner radius away from both adjacent edges.
    let outerInset = asin((corner + halfGap) / (outer - corner))
    let innerInset = asin((corner + halfGap) / (inner + corner))
    func point(_ angle: Double, _ radius: Double) -> CGPoint {
      CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
    }

    var path = Path()
    path.addArc(center: center, radius: outer,
      startAngle: .radians(start + outerInset), endAngle: .radians(end - outerInset),
      clockwise: false)
    path.addArc(center: point(end - outerInset, outer - corner), radius: corner,
      startAngle: .radians(end - outerInset), endAngle: .radians(end + .pi / 2),
      clockwise: false)
    path.addArc(center: point(end - innerInset, inner + corner), radius: corner,
      startAngle: .radians(end + .pi / 2), endAngle: .radians(end - innerInset + .pi),
      clockwise: false)
    path.addArc(center: center, radius: inner,
      startAngle: .radians(end - innerInset), endAngle: .radians(start + innerInset),
      clockwise: true)
    path.addArc(center: point(start + innerInset, inner + corner), radius: corner,
      startAngle: .radians(start + innerInset + .pi), endAngle: .radians(start + 1.5 * .pi),
      clockwise: false)
    path.addArc(center: point(start + outerInset, outer - corner), radius: corner,
      startAngle: .radians(start - .pi / 2), endAngle: .radians(start + outerInset),
      clockwise: false)
    path.closeSubpath()

    return path
  }
}
#endif
