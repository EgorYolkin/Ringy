// swift-tools-version: 5.9
import PackageDescription

var dependencies: [Target.Dependency] = ["RingCore"]
var targets: [Target] = [
  .target(name: "RingCore"),
  .testTarget(name: "RingCoreTests", dependencies: ["RingCore", "Ringy"]),
]
#if os(Windows)
dependencies.append("WindowsHost")
targets.append(.target(
  name: "WindowsHost",
  linkerSettings: ["user32", "gdi32", "gdiplus", "ole32", "shell32", "windowsapp", "uuid"]
    .map { .linkedLibrary($0) }))
#endif
targets.append(.executableTarget(name: "Ringy", dependencies: dependencies))
let package = Package(
  name: "Ringy", platforms: [.macOS(.v14)], targets: targets, cxxLanguageStandard: .cxx20)
