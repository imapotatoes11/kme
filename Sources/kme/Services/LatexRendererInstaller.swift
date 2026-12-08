import Foundation

struct LatexRendererCommand {
    let executable: URL
    var arguments: [String] = []
}

#if os(macOS) || os(Linux)
enum LatexRendererInstaller {
    enum Failure: Error {
        case overrideMissing, storage, node, packages

        var message: String {
            switch self {
            case .overrideMissing: return "LaTeX: KME_LATEX_RENDERER is not executable"
            case .storage: return "LaTeX: could not save the renderer"
            case .node: return "LaTeX: could not set up Node.js"
            case .packages: return "LaTeX: could not install MathJax"
            }
        }
    }

    private static let runtimeVersion = "24.23.0"
    private static let packages = ["@mathjax/src@4.1.3", "@mathjax/mathjax-newcm-font@4.1.3", "sharp@0.34.5"]
    private static let manager = FileManager.default

    static func prepare(in root: URL, environment: [String: String] = ProcessInfo.processInfo.environment,
                        onInstall: () -> Void) throws -> LatexRendererCommand {
        if let override = environment["KME_LATEX_RENDERER"], !override.isEmpty {
            let path = (override as NSString).expandingTildeInPath
            guard manager.isExecutableFile(atPath: path) else { throw Failure.overrideMissing }
            return LatexRendererCommand(executable: URL(fileURLWithPath: path))
        }
        let manual = root.appendingPathComponent("kme-latex")
        if manager.isExecutableFile(atPath: manual.path) { return LatexRendererCommand(executable: manual) }

        let installed = root.appendingPathComponent("renderer-v1", isDirectory: true)
        let script = installed.appendingPathComponent("render.mjs")
        let source = Data(LatexRendererScript.source.utf8)
        let portable = root.appendingPathComponent("node-v\(runtimeVersion)", isDirectory: true)
        let localNode = nodeInstallations(portable: portable, path: environment["PATH"] ?? "")
            .first(where: supportsRenderer)
        let needsPackages = !manager.fileExists(atPath: script.path)
        if let localNode, !needsPackages {
            if (try? Data(contentsOf: script)) != source { try source.write(to: script, options: .atomic) }
            return LatexRendererCommand(executable: localNode.node, arguments: [script.path])
        }

        onInstall()
        let staging = root.appendingPathComponent(".setup-\(UUID().uuidString)", isDirectory: true)
        do {
            try manager.createDirectory(at: staging, withIntermediateDirectories: true,
                                        attributes: [.posixPermissions: 0o700])
        } catch {
            throw Failure.storage
        }
        defer { try? manager.removeItem(at: staging) }

        let node = try localNode ?? installNode(in: staging, destination: portable)
        if needsPackages {
            let renderer = staging.appendingPathComponent("renderer", isDirectory: true)
            let userConfig = staging.appendingPathComponent("user.npmrc")
            let globalConfig = staging.appendingPathComponent("global.npmrc")
            do {
                try manager.createDirectory(at: renderer, withIntermediateDirectories: false)
                try Data().write(to: userConfig)
                try Data().write(to: globalConfig)
            } catch {
                throw Failure.storage
            }
            let cache = staging.appendingPathComponent("npm-cache", isDirectory: true)
            var npmEnvironment = ProcessInfo.processInfo.environment
            npmEnvironment["PATH"] = [node.bin.path, npmEnvironment["PATH"] ?? "/usr/bin:/bin"].joined(separator: ":")
            guard run(node.npm, [
                "install", "--prefix", renderer.path, "--cache", cache.path,
                "--userconfig", userConfig.path, "--globalconfig", globalConfig.path, "--ignore-scripts",
                "--no-audit", "--no-fund", "--fetch-retries=1", "--registry=https://registry.npmjs.org/"
            ] + packages, timeout: 120, directory: renderer, environment: npmEnvironment)
            else { throw Failure.packages }
            do {
                try source.write(to: renderer.appendingPathComponent("render.mjs"))
                try publish(renderer, to: installed, checking: script)
            } catch {
                throw Failure.storage
            }
        }
        if (try? Data(contentsOf: script)) != source { try source.write(to: script, options: .atomic) }
        return LatexRendererCommand(executable: node.node, arguments: [script.path])
    }

    private struct NodeInstallation {
        let bin: URL

        var node: URL { bin.appendingPathComponent("node") }
        var npm: URL { bin.appendingPathComponent("npm") }
    }

    private static func nodeInstallations(portable: URL, path: String) -> [NodeInstallation] {
        let home = AppPaths.home
        let nvm = URL(fileURLWithPath: "\(home)/.nvm/versions/node", isDirectory: true)
        let versions = (try? manager.contentsOfDirectory(at: nvm, includingPropertiesForKeys: nil)) ?? []
        let fallbacks = [
            "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "\(home)/.volta/bin",
            "/opt/homebrew/opt/node@22/bin", "/usr/local/opt/node@22/bin"
        ] + versions.sorted {
            $0.lastPathComponent.compare($1.lastPathComponent, options: .numeric) == .orderedDescending
        }.map { $0.appendingPathComponent("bin").path }
        var seen = Set<String>()
        return ([portable.appendingPathComponent("bin").path] + path.split(separator: ":").map(String.init) + fallbacks)
            .filter { $0.hasPrefix("/") && seen.insert($0).inserted }
            .map { NodeInstallation(bin: URL(fileURLWithPath: $0, isDirectory: true)) }
    }

    private static func supportsRenderer(_ installation: NodeInstallation) -> Bool {
        guard manager.isExecutableFile(atPath: installation.node.path),
              manager.isExecutableFile(atPath: installation.npm.path) else { return false }
        return run(installation.node, ["-e",
            "const [major, minor] = process.versions.node.split('.').map(Number); process.exit(major > 22 || (major === 22 && minor >= 7) ? 0 : 1)"
        ], timeout: 4)
    }

    private static func installNode(in staging: URL, destination: URL) throws -> NodeInstallation {
        guard let release = runtimeArchive else { throw Failure.node }
        let base = "node-v\(runtimeVersion)-\(release.platform).tar.gz"
        let archive = staging.appendingPathComponent(base)
        let checksums = staging.appendingPathComponent("SHASUMS256.txt")
        let unpacked = staging.appendingPathComponent("node", isDirectory: true)
        let installation = NodeInstallation(bin: unpacked.appendingPathComponent("bin"))
        let destinationNode = NodeInstallation(bin: destination.appendingPathComponent("bin"))
        try Data("\(release.sha256)  \(base)\n".utf8).write(to: checksums)
        try manager.createDirectory(at: unpacked, withIntermediateDirectories: false)
        guard run(URL(fileURLWithPath: "/usr/bin/curl"), [
            "--fail", "--silent", "--show-error", "--location", "--proto", "=https",
            "--max-time", "90", "--max-filesize", "80000000", "--output", archive.path,
            "https://nodejs.org/dist/v\(runtimeVersion)/\(base)"
        ], timeout: 95) else { throw Failure.node }
#if os(macOS)
        let checksumTool = "/usr/bin/shasum"
        let checksumArguments = ["-a", "256", "-c", checksums.path]
#else
        let checksumTool = "/usr/bin/sha256sum"
        let checksumArguments = ["-c", checksums.path]
#endif
        guard run(URL(fileURLWithPath: checksumTool), checksumArguments, timeout: 15, directory: staging),
              run(URL(fileURLWithPath: "/usr/bin/tar"), [
                  "-xzf", archive.path, "--strip-components=1", "-C", unpacked.path
              ], timeout: 35), supportsRenderer(installation)
        else { throw Failure.node }
        try publish(unpacked, to: destination, checking: destinationNode.node)
        return destinationNode
    }

    /// Another editor can publish a complete installation while this one works.
    private static func publish(_ staging: URL, to target: URL, checking completedFile: URL) throws {
        do {
            try manager.moveItem(at: staging, to: target)
        } catch {
            guard manager.fileExists(atPath: completedFile.path) else { throw error }
        }
    }

    private static func run(_ executable: URL, _ arguments: [String], timeout: TimeInterval,
                            directory: URL? = nil, environment: [String: String]? = nil) -> Bool {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = directory
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let completed = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in completed.signal() }
        do { try process.run() } catch { return false }
        guard completed.wait(timeout: .now() + timeout) == .success else {
            if process.isRunning { process.terminate() }
            return false
        }
        return process.terminationStatus == 0
    }

    // Published SHA-256 checksums from the pinned Node.js release.
    private static var runtimeArchive: (platform: String, sha256: String)? {
#if os(macOS) && arch(arm64)
        return ("darwin-arm64", "fceeebf57c1f4f18aa6aa92114e60e3a55fa8a31210fffac52a2886b24a957c6")
#elseif os(macOS) && arch(x86_64)
        return ("darwin-x64", "fea7684ed898b204119a840a8283e7062eb61c5a185c1965996d2ebfc36ef666")
#elseif os(Linux) && arch(arm64)
        return ("linux-arm64", "bf65da170e4379961830989f2ae8e56cc537797ff836568da955ea66a267a7fd")
#elseif os(Linux) && arch(x86_64)
        return ("linux-x64", "87245483164e626bcc267117435d5642609c53df37a26cc51d9545cc9956b49a")
#else
        return nil
#endif
    }
}
#endif
