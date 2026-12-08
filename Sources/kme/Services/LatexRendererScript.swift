/// Embedded so the standalone kme binary can provision the helper.
enum LatexRendererScript {
    static let source = #"""
import { readFileSync } from "node:fs";
import sharp from "sharp";

const source = readFileSync(0, "utf8");
const appearance = process.argv[2];
const display = process.argv[3] !== "inline";
if (Buffer.byteLength(source) > 8192 || !["light", "dark"].includes(appearance)) {
    process.exit(1);
}

globalThis.MathJax = {
    loader: {
        paths: { mathjax: "@mathjax/src/bundle" },
        load: ["input/tex-base", "[tex]/ams", "output/svg", "adaptors/liteDOM"],
        require: (file) => import(file),
    },
    output: { font: "mathjax-newcm", fontPath: "@mathjax/mathjax-newcm-font" },
    svg: { fontCache: "none" },
    tex: {
        packages: { "[+]": ["ams"] },
        formatError: (_jax, error) => { throw error; },
    },
    startup: { typeset: false },
};

try {
    await import("@mathjax/src/bundle/startup.js");
    await MathJax.startup.promise;
    const adaptor = MathJax.startup.adaptor;
    const node = await MathJax.tex2svgPromise(source, { display });
    const [svg] = adaptor.tags(node, "svg");
    if (!svg) throw new Error("No equation image");
    const [, , width, height] = adaptor.getAttribute(svg, "viewBox").split(/\s+/).map(Number);
    if (!(width > 0 && height > 0)) throw new Error("Empty or invalid equation image");

    const scale = Math.min(display ? 0.048 : 0.028, 1600 / width, 512 / height);
    adaptor.setAttribute(svg, "width", String(Math.max(1, Math.ceil(width * scale))));
    adaptor.setAttribute(svg, "height", String(Math.max(1, Math.ceil(height * scale))));
    adaptor.setAttribute(svg, "color", appearance === "dark" ? "#ebebeb" : "#252525");
    const png = await sharp(Buffer.from(adaptor.serializeXML(svg))).png().toBuffer();
    process.stdout.write(png);
} catch {
    // kme keeps the original Markdown visible on renderer errors.
    process.exitCode = 1;
} finally {
    if (typeof MathJax.done === "function") MathJax.done();
}
"""#
}
