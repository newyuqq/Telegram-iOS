// Build the two QR-center Lottie resources, retaining the 54-frame camera atlas contract.
import { gzipSync } from "node:zlib";
import { writeFileSync } from "node:fs";

const fixed = k => ({ a: 0, k });
const loop = (a, b) => ({ a: 1, k: [a, b, a].map((s, frame) => ({
    t: frame * 27, s, i: { x: 0.58, y: 1 }, o: { x: 0.42, y: 0 }
})) });
const fill = color => ({ ty: "fl", c: fixed(color), o: fixed(100), r: 1 });
const transform = {
    p: fixed([0, 0]), a: fixed([0, 0]), s: fixed([100, 100]), r: fixed(0), o: fixed(100)
};

// Cubic Bézier handles relative to each vertex of the two ribbon paths in YuGram.svg.
function ribbon(v, i, o, color) {
    return { ty: "gr", it: [
        { ty: "sh", ks: fixed({ c: true, v, i, o }) },
        fill(color),
        { ty: "tr", ...transform }
    ] };
}
const z = [0, 0];
const arm = ribbon(
    [[194, 286], [231, 228], [298, 228], [418, 293], [547, 533], [456, 681]],
    [z, [-36, 0], z, [-24, -45], z, z],
    [[-15, -32], z, [61, 0], z, z, z],
    [0.51, 0.92, 1, 1]
);
const stem = ribbon(
    [[373, 783], [444, 550], [464, 505], [649, 270], [762, 224], [802, 224], [828, 283],
     [616, 551], [594, 595], [562, 702], [405, 823]],
    [[-8, 27], [-15, 64], [-10, 15], z, [-51, 0], z, [22, -29], z, [5, -17], z, [81, -14]],
    [[29, -85], [3, -15], z, [25, -31], z, [34, 0], z, [-10, 12], z, [-20, 68], [-29, 5]],
    [1, 1, 1, 1]
);
const base = { ddd: 0, ty: 4, sr: 1, ip: 0, op: 54, st: 0, bm: 0 };
const monogram = {
    ...base, ind: 1, nm: "YuGram", shapes: [stem, arm],
    ks: { ...transform, a: fixed([512, 512, 0]), p: loop([256, 260, 0], [256, 251, 0]),
          s: fixed([41, 41, 100]), r: loop([-2], [2]) }
};
const background = {
    ...base, ind: 2, nm: "YuGram background", ks: { ...transform, p: fixed([256, 256, 0]) },
    shapes: [{ ty: "gr", it: [
        { ty: "el", d: 1, s: fixed([414, 414]), p: fixed(z) },
        { ty: "gf", o: fixed(100), r: 1, t: 1, s: fixed([-108, -176]), e: fixed([106, 176]),
          g: { p: 3, k: fixed([0, 0.1, 0.76, 1, 0.55, 0.27, 0.25, 0.91, 1, 0.47, 0.2, 0.95]) } },
        { ty: "tr", ...transform }
    ] }]
};
for (const plain of [true, false]) {
    const name = plain ? "PlaneLogoPlain" : "PlaneLogo";
    const animation = { v: "5.5.2", fr: 60, ip: 0, op: 54, w: 512, h: 512, ddd: 0, assets: [],
        layers: plain ? [monogram] : [monogram, background] };
    writeFileSync("Telegram/Telegram-iOS/Resources/" + name + ".tgs", gzipSync(JSON.stringify(animation)));
}
