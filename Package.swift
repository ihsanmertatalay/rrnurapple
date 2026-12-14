// swift-tools-version:5.9
// Bu paket yalnızca çekirdek mantığın (ağ modelleri, soket protokolü, hesaplar) Linux/macOS üzerinde
// hızlıca derlenip test edilebilmesi içindir:  swift test
// Uygulamanın kendisi Xcode projesiyle derlenir (bkz. project.yml ve README).
import PackageDescription

let package = Package(
    name: "NurRadyoCore",
    targets: [
        .target(name: "NurRadyoCore", path: "NurRadyo/Core"),
        .testTarget(name: "NurRadyoCoreTests", dependencies: ["NurRadyoCore"], path: "NurRadyoTests/Core"),
    ]
)
