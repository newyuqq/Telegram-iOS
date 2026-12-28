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

// Cubic Bézier handles relative to each vertex of the folded paper paths in YuGram.svg.
function facet(v, i, o, color) {
    return { ty: "gr", it: [
        { ty: "sh", ks: fixed({ c: true, v, i, o }) },
        fill(color),
        { ty: "tr", ...transform }
    ] };
}
const z = [0, 0];
const underside = facet(
    [[413, 740], [456, 572], [574, 652], [457, 754]],
    [[5, 24], z, z, z],
    [z, z, z, [-16, 14]],
    [0.36, 0.59, 0.92, 1]
);
const crease = facet(
    [[339, 551], [712, 305], [734, 351], [491, 607], [461, 732], [413, 740]],
    [z, z, z, z, z, [9, 31]],
    [z, z, z, z, [-5, 35], z],
    [0.52, 0.89, 1, 1]
);
const paper = facet(
    [[178, 462], [789, 202], [855, 260], [743, 760], [668, 789], [471, 648],
     [467, 595], [704, 344], [690, 330], [366, 549], [313, 555], [178, 508]],
    [[-28, 12], z, [11, -49], z, [34, 24], z, [-15, 15], z, [13, -8], z, [20, 7], z],
    [z, [50, -21], z, [-9, 42], z, [-17, -12], z, [10, -11], z, [-16, 11], z, [-29, -10]],
    [1, 1, 1, 1]
);
const base = { ddd: 0, ty: 4, sr: 1, ip: 0, op: 54, st: 0, bm: 0 };
const airplane = {
    ...base, ind: 1, nm: "YuGram", shapes: [paper, crease, underside],
    ks: { ...transform, a: fixed([512, 512, 0]), p: loop([256, 260, 0], [256, 251, 0]),
          s: fixed([38, 38, 100]), r: loop([-2], [2]) }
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
        layers: plain ? [airplane] : [airplane, background] };
    writeFileSync("Telegram/Telegram-iOS/Resources/" + name + ".tgs", gzipSync(JSON.stringify(animation)));
}
