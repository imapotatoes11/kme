import Foundation

/// Runs an optional local renderer on a worker and keeps the last few results
/// in memory, including failures so invalid TeX is never retried every frame.
final class LatexPreview {
    struct Equation: Hashable {
        let source: String
        let dark: Bool
        var display = true
    }

    struct Image {
        let equation: Equation
        let bitmap: Bitmap
        var row: Int
        var column: Int
        var rows: Int
        let columns: Int
        var centerHorizontally = false
        var yOffset = 0

        func sizeParameters(cellPixels: (width: Double, height: Double)) -> String {
            let scale = scaleFactors(cellPixels: cellPixels)
            if min(scale.horizontal, scale.vertical) >= 1 { return "" }
            // Kitty derives the other dimension from the PNG's aspect ratio.
            return scale.horizontal <= scale.vertical ? ",c=\(columns)" : ",r=\(rows)"
        }

        func displayHeight(cellPixels: (width: Double, height: Double)) -> Double {
            let scale = scaleFactors(cellPixels: cellPixels)
            return Double(bitmap.height) * min(1, scale.horizontal, scale.vertical)
        }

        func horizontalPlacement(cellPixels: (width: Double, height: Double)) -> (column: Int, pixels: Int) {
            guard centerHorizontally else { return (column, 0) }
            let scale = scaleFactors(cellPixels: cellPixels)
            let sparePixels = Double(columns) * cellPixels.width - Double(bitmap.width) * min(1, scale.horizontal, scale.vertical)
            let inset = max(0, sparePixels / 2)
            let wholeColumns = Int(inset / cellPixels.width)
            return (column + wholeColumns, Int(inset - Double(wholeColumns) * cellPixels.width))
        }

        private func scaleFactors(cellPixels: (width: Double, height: Double)) -> (horizontal: Double, vertical: Double) {
            let horizontal = Double(columns) * cellPixels.width / Double(bitmap.width)
            let vertical = Double(rows) * cellPixels.height / Double(bitmap.height)
            return (horizontal, vertical)
        }
    }

    struct Bitmap {
        let png: Data
        let width: Int
        let height: Int

        init?(png: Data) {
            let header = Array(png.prefix(24))
            guard png.count >= 33, header.starts(with: [137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82])
            else { return nil }
            let width = header[16..<20].reduce(0) { ($0 << 8) | Int($1) }
            let height = header[20..<24].reduce(0) { ($0 << 8) | Int($1) }
            guard width > 0, height > 0, width <= Int32.max, height <= Int32.max else { return nil }
            self.png = png
            self.width = width
            self.height = height
        }
    }

    private enum Cached {
        case image(Bitmap)
        case failed
    }

    private let probeID = UInt32.random(in: 1...UInt32.max)
    private var probeDeadline: TimeInterval?
    private var renderer: LatexRendererCommand?
    private var preparingRenderer = false
    private var rendererPreparationFailed = false
    private var isRendering = false
    private var cached: [Equation: Cached] = [:]
    private var cacheOrder: [Equation] = []
    private var uploaded: [Equation: UInt32] = [:]
    private var placements: [(image: UInt32, placement: Int)] = []
    private(set) var graphicsAvailable = false
    var available: Bool { graphicsAvailable && renderer != nil }

    func prepareRenderer(in root: URL, onStatus: @escaping (String) -> Void, onReady: @escaping () -> Void) {
#if os(macOS) || os(Linux)
        guard renderer == nil, !preparingRenderer, !rendererPreparationFailed else { return }
        preparingRenderer = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            var installed = false
            let result = Result {
                try LatexRendererInstaller.prepare(in: root) {
                    installed = true
                    DispatchQueue.main.async { onStatus("Installing LaTeX renderer…") }
                }
            }
            let didInstall = installed
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.preparingRenderer = false
                switch result {
                case .success(let command):
                    self.renderer = command
                    if didInstall { onStatus("LaTeX renderer ready") }
                    onReady()
                case .failure(let error):
                    self.rendererPreparationFailed = true
                    onStatus((error as? LatexRendererInstaller.Failure)?.message ?? "LaTeX setup failed")
                }
            }
        }
#endif
    }

    func didDisable() {
        rendererPreparationFailed = false
        if !graphicsAvailable { probeDeadline = nil }
    }

    func beginProbe() -> String? {
#if os(macOS) || os(Linux)
        guard probeDeadline == nil else { return nil }
        probeDeadline = ProcessInfo.processInfo.systemUptime + 2
        // Query the same format and transfer medium used by actual equations.
        let png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR4nGNgAAIAAAUAAXpeqz8AAAAASUVORK5CYII="
        return Self.command("a=q,i=\(probeID),f=100,t=d;\(png)")
#else
        return nil
#endif
    }

    func handleReply(_ reply: String) -> Bool {
        guard !graphicsAvailable, let probeDeadline,
              ProcessInfo.processInfo.systemUptime <= probeDeadline else { return false }
        let parts = reply.split(separator: ";", maxSplits: 1)
        guard parts.count == 2, parts[1] == "OK",
              parts[0].split(separator: ",").contains(Substring("i=\(probeID)"))
        else { return false }
        graphicsAvailable = true
        return true
    }

    func bitmap(for equation: Equation, request: Bool = true, onUpdate: @escaping () -> Void) -> Bitmap? {
        guard equation.source.utf8.count <= 8192 else { return nil }
        if let result = cached[equation] {
            if case .image(let data) = result { return data }
            return nil
        }
        guard request, !isRendering, let renderer else { return nil }
        isRendering = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let data = Self.render(equation, using: renderer)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.isRendering = false
                self.cached[equation] = data.map(Cached.image) ?? .failed
                self.cacheOrder.append(equation)
                if self.cacheOrder.count > 24 {
                    self.cached.removeValue(forKey: self.cacheOrder.removeFirst())
                }
                onUpdate()
            }
        }
        return nil
    }

    /// Drop only this editor's placements. Reuse image data while it is visible.
    func frame(_ images: [Image], cellPixels: (width: Double, height: Double) = (8, 16))
        -> (beforeText: String, afterText: String) {
        let visible = Set(images.map(\.equation))
        var before = ""
        let expired = Set(uploaded.filter { !visible.contains($0.key) }.values)
        for id in expired {
            before += Self.command("a=d,d=I,i=\(id),q=2")
        }
        for placement in placements where !expired.contains(placement.image) {
            before += Self.command("a=d,d=i,i=\(placement.image),p=\(placement.placement),q=2")
        }
        uploaded = uploaded.filter { visible.contains($0.key) }
        placements.removeAll(keepingCapacity: true)

        var after = ""
        for (index, image) in images.enumerated() {
            let id: UInt32
            if let existing = uploaded[image.equation] {
                id = existing
            } else {
                id = UInt32.random(in: 1...UInt32.max)
                uploaded[image.equation] = id
                after += Self.transmit(image.bitmap.png, id: id)
            }
            let placement = index + 1
            placements.append((id, placement))
            let size = image.sizeParameters(cellPixels: cellPixels)
            let horizontal = image.horizontalPlacement(cellPixels: cellPixels)
            let xOffset = horizontal.pixels > 0 ? ",X=\(horizontal.pixels)" : ""
            let yOffset = image.yOffset > 0 ? ",Y=\(image.yOffset)" : ""
            after += "\u{1B}[\(image.row);\(horizontal.column)H"
                + Self.command("a=p,i=\(id),p=\(placement)\(size)\(xOffset)\(yOffset),C=1,q=2")
        }
        return (before, after)
    }

    static func transmit(_ png: Data, id: UInt32) -> String {
        let encoded = png.base64EncodedData()
        var output = ""
        for start in stride(from: 0, to: encoded.count, by: 4096) {
            let end = min(start + 4096, encoded.count)
            let more = end < encoded.count ? 1 : 0
            let control = start == 0 ? "a=t,f=100,t=d,i=\(id),q=2," : ""
            output += command("\(control)m=\(more);" + String(decoding: encoded[start..<end], as: UTF8.self))
        }
        return output
    }

    private static func command(_ body: String) -> String { "\u{1B}_G\(body)\u{1B}\\" }

    private static func render(_ equation: Equation, using renderer: LatexRendererCommand) -> Bitmap? {
#if os(macOS) || os(Linux)
        let manager = FileManager.default
        let directory = manager.temporaryDirectory.appendingPathComponent("kme-latex-\(UUID().uuidString)")
        do {
            try manager.createDirectory(at: directory, withIntermediateDirectories: false,
                                        attributes: [.posixPermissions: 0o700])
            defer { try? manager.removeItem(at: directory) }
            let input = directory.appendingPathComponent("source.tex")
            let output = directory.appendingPathComponent("image.png")
            try Data(equation.source.utf8).write(to: input)
            try Data().write(to: output)
            let stdin = try FileHandle(forReadingFrom: input)
            let stdout = try FileHandle(forUpdating: output)
            defer { try? stdin.close(); try? stdout.close() }

            let process = Process()
            process.executableURL = renderer.executable
            process.arguments = renderer.arguments + [equation.dark ? "dark" : "light"]
            if !equation.display { process.arguments?.append("inline") }
            process.standardInput = stdin
            process.standardOutput = stdout
            process.standardError = FileHandle.nullDevice
            let completed = DispatchSemaphore(value: 0)
            process.terminationHandler = { _ in completed.signal() }
            try process.run()
            guard completed.wait(timeout: .now() + 5) == .success else {
                if process.isRunning { process.terminate() }
                return nil
            }
            guard process.terminationStatus == 0, try stdout.seekToEnd() <= 512 * 1024 else { return nil }
            try stdout.seek(toOffset: 0)
            guard let data = try stdout.readToEnd() else { return nil }
            return Bitmap(png: data)
        } catch {
            // An unavailable renderer or an invalid expression leaves the source visible.
            return nil
        }
#else
        return nil
#endif
    }
}
