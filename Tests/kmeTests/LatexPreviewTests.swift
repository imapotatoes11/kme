import XCTest
@testable import kme

final class LatexPreviewTests: XCTestCase {
#if os(macOS) || os(Linux)
    func testInstallerProvisionsOnceAndDoesNotOverwriteManualOverride() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("kme-test-latex-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let bin = root.appendingPathComponent("bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let node = bin.appendingPathComponent("node")
        let npm = bin.appendingPathComponent("npm")
        try Data("#!/bin/sh\n[ \"$1\" = \"-e\" ]\n".utf8).write(to: node)
        let npmStub = """
        #!/bin/sh
        [ "$1" = "install" ] && [ "$2" = "--prefix" ] && [ -d "$3" ] || exit 1
        printf '%s\n' "$@" > "$3/npm-arguments"
        """
        try Data(npmStub.utf8).write(to: npm)
        for command in [node, npm] {
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: command.path)
        }
        let renderer = root.appendingPathComponent("latex")
        var installs = 0

        let override = try LatexRendererInstaller.prepare(in: renderer, environment: ["KME_LATEX_RENDERER": node.path]) {
            XCTFail("An explicit renderer must bypass provisioning")
        }
        XCTAssertEqual(override.executable.path, node.path)
        XCTAssertFalse(FileManager.default.fileExists(atPath: renderer.path))

        let environment = ["PATH": bin.path]
        let first = try LatexRendererInstaller.prepare(in: renderer, environment: environment) { installs += 1 }
        let second = try LatexRendererInstaller.prepare(in: renderer, environment: environment) { installs += 1 }
        XCTAssertEqual(installs, 1)
        XCTAssertEqual(first.arguments, second.arguments)
        XCTAssertEqual(first.executable.path, node.path)
        let script = URL(fileURLWithPath: try XCTUnwrap(first.arguments.first))
        XCTAssertTrue(try String(contentsOf: script, encoding: .utf8).contains("tex2svgPromise"))
        try Data("previous renderer".utf8).write(to: script)
        _ = try LatexRendererInstaller.prepare(in: renderer, environment: environment) { installs += 1 }
        XCTAssertEqual(installs, 1)
        XCTAssertTrue(try String(contentsOf: script, encoding: .utf8).contains("tex2svgPromise"))
        let args = try String(contentsOf: script.deletingLastPathComponent().appendingPathComponent("npm-arguments"),
                              encoding: .utf8)
        XCTAssertTrue(args.contains("--ignore-scripts"))
        XCTAssertTrue(args.contains("@mathjax/src@"))
        let parts = args.components(separatedBy: "\n")
        let userConfigIndex = try XCTUnwrap(parts.firstIndex(of: "--userconfig"))
        let globalConfigIndex = try XCTUnwrap(parts.firstIndex(of: "--globalconfig"))
        XCTAssertNotEqual(parts[userConfigIndex + 1], parts[globalConfigIndex + 1])
        let files = try FileManager.default.contentsOfDirectory(atPath: renderer.path)
        XCTAssertFalse(files.contains { $0.hasPrefix(".setup-") })
    }
#endif

    func testFindsOnlyCompleteDisplayBlocksOutsideFrontmatterAndCode() {
        let lines = [
            "---", "$$ignored$$", "---", "Price is $5 and $x$ is inline.",
            "````text", "```", "$$in a fence$$", "````",
            "$$", "\\frac{1}{2}", "$$", "$$x^2$$", "\\$$escaped$$", "$$", "unclosed"
        ]
        XCTAssertEqual(MarkdownLatexBlock.find(in: lines[...]), [
            MarkdownLatexBlock(lines: 8...10, source: "\\frac{1}{2}")
        ])
    }

    func testGraphicsReplyDoesNotLeakIntoKeysOrPaste() {
        var input = TerminalInput()
        XCTAssertTrue(input.consume(Data("\u{1B}_G".utf8)).isEmpty)
        XCTAssertTrue(input.consume(Data("i=42;OK\u{1B}".utf8)).isEmpty)
        let events = input.consume(Data("\\a\u{1B}[200~x\u{1B}_Gy\u{1B}[201~".utf8))
        XCTAssertEqual(events.count, 3)
        guard events.count == 3,
              case .graphicsReply("i=42;OK") = events[0],
              case .keys("a") = events[1],
              case .paste("x\u{1B}_Gy") = events[2]
        else { return XCTFail("Terminal replies, keys and paste were not framed separately") }
    }

    func testFrameUploadsOnceAndOnlyDeletesItsOwnArtwork() throws {
        let preview = LatexPreview()
        let png = pngFixture(width: 60, height: 24)
        let image = LatexPreview.Image(
            equation: .init(source: "x", dark: true), bitmap: try XCTUnwrap(LatexPreview.Bitmap(png: png)),
            row: 3, column: 5, rows: 2, columns: 40, centerHorizontally: true)
        let first = preview.frame([image])
        XCTAssertTrue(first.beforeText.isEmpty)
        XCTAssertTrue(first.afterText.contains("a=t,f=100"))
        XCTAssertTrue(first.afterText.contains("m=1;"))
        XCTAssertTrue(first.afterText.contains("m=0;"))
        XCTAssertTrue(first.afterText.contains("\u{1B}[3;21H"))
        XCTAssertTrue(first.afterText.contains(",X=2,"))
        XCTAssertFalse(first.afterText.contains(",c="))
        XCTAssertFalse(first.afterText.contains(",r="))
        let next = preview.frame([image])
        XCTAssertTrue(next.beforeText.contains("a=d,d=i,i="))
        XCTAssertFalse(next.afterText.contains("a=t,"))
        XCTAssertTrue(next.afterText.contains("a=p,i="))
        XCTAssertTrue(preview.frame([]).beforeText.contains("a=d,d=I,i="))
        XCTAssertTrue(preview.frame([]).beforeText.isEmpty)
    }

    func testImageFitSendsOnlyTheLimitingAxis() throws {
        let preview = LatexPreview()
        let bitmap = try XCTUnwrap(LatexPreview.Bitmap(png: pngFixture(width: 400, height: 100)))
        let image = LatexPreview.Image(equation: .init(source: "equation", dark: false), bitmap: bitmap,
                                       row: 3, column: 1, rows: 3, columns: 40, centerHorizontally: true)
        let tallCells = preview.frame([image], cellPixels: (8, 32)).afterText
        XCTAssertTrue(tallCells.contains(",c=40,"))
        XCTAssertFalse(tallCells.contains(",r="))
        XCTAssertTrue(tallCells.contains("\u{1B}[3;1H"))
        XCTAssertFalse(tallCells.contains(",X="))
        let shortCells = preview.frame([image], cellPixels: (10, 16)).afterText
        XCTAssertFalse(shortCells.contains(",c="))
        XCTAssertTrue(shortCells.contains(",r=3,"))
        XCTAssertTrue(shortCells.contains("\u{1B}[3;11H"))
        XCTAssertTrue(shortCells.contains(",X=4,"))
    }

    func testBitmapRejectsMissingOrInvalidDimensions() {
        XCTAssertNil(LatexPreview.Bitmap(png: Data(repeating: 0, count: 100)))
        XCTAssertNil(LatexPreview.Bitmap(png: pngFixture(width: 0, height: 24)))
        XCTAssertNil(LatexPreview.Bitmap(png: pngFixture(width: 24, height: UInt32.max)))
    }

    func testInlineMathKeepsSourceRangesAndIgnoresEscapedCurrencyAndCode() {
        let line = "Price $5 or $10. `$code$` and \\$escaped. Then $x^2$ plus $$\\frac{1}{2}$$."
        let chars = Array(line)
        let spans = MarkdownLatexInline.find(in: line)
        XCTAssertEqual(spans.map { String(chars[$0.range]) }, ["$x^2$", "$$\\frac{1}{2}$$"])
        XCTAssertEqual(spans.map(\.source), ["x^2", "\\frac{1}{2}"])
        XCTAssertEqual(spans.map(\.display), [false, true])
        XCTAssertEqual(MarkdownLatexInline.find(in: "It costs $5, then $x$ varies.").map(\.source), ["x"])
    }

    func testPaddingRowsMapToTheirDocumentLineInBothWrapModes() {
        let state = EditorState(filePath: NSTemporaryDirectory() + UUID().uuidString + ".md")
        state.document = Document(content: "above\nBefore $$\\frac{1}{2}$$ after\nbelow\n")
        for wrapped in [true, false] {
            state.wordWrap = wrapped
            state.inlineLatexPadding = [1: [0]]
            state.scrollOffset = 0
            for row in 1...3 {
                state.mousePress(row: row, col: 5, viewportWidth: 80)
                XCTAssertEqual(state.document.cursorLine, 1)
            }
            state.mousePress(row: 4, col: 0, viewportWidth: 80)
            XCTAssertEqual(state.document.cursorLine, 2)
        }
    }

    private func pngFixture(width: UInt32, height: UInt32) -> Data {
        var png = Data([137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82])
        for dimension in [width, height] {
            var bigEndian = dimension.bigEndian
            withUnsafeBytes(of: &bigEndian) { png.append(contentsOf: $0) }
        }
        png.append(Data(repeating: 0, count: 4096))
        return png
    }
}
