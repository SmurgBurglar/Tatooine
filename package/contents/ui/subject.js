.pragma library

// Finds the point a picture is "about": the face in a portrait, or an emblem,
// character or object that stands out. Works on a small RGBA thumbnail. This
// is a set of visual rules rather than real recognition: portraits are
// mirror-symmetric figures that run off the bottom edge, and emblems are
// compact areas that look unlike the rest of the picture.
//
// Returns { x, y, kind } with x and y from 0 to 1; kind is "face", "emblem",
// or "detail" when nothing stands out.
//
// The search takes a while, so it is a generator that pauses often: call
// next() until done to spread it out and keep the desktop responsive.
function* search(pixels, w, h) {
    const n = w * h;
    const lab = toLab(pixels, n);
    yield;
    const edges = edgeMap(lab, w, h);
    yield;
    return (yield* findFace(lab, edges, w, h)) || (yield* findEmblem(lab, edges, w, h)) || detailCentre(edges, w, h);
}

// OKLab with hue differences boosted: they are numerically small but visible.
function toLab(pixels, n) {
    const lab = new Float64Array(n * 3);
    const linear = [];
    for (let v = 0; v < 256; ++v) {
        const s = v / 255;
        linear.push(s <= 0.04045 ? s / 12.92 : Math.pow((s + 0.055) / 1.055, 2.4));
    }
    for (let i = 0; i < n; ++i) {
        const r = linear[pixels[i * 4]], g = linear[pixels[i * 4 + 1]], b = linear[pixels[i * 4 + 2]];
        const l = Math.cbrt(0.4122 * r + 0.5363 * g + 0.0514 * b);
        const m = Math.cbrt(0.2119 * r + 0.6807 * g + 0.1074 * b);
        const s = Math.cbrt(0.0883 * r + 0.2817 * g + 0.6300 * b);
        lab[i * 3] = 0.2105 * l + 0.7936 * m - 0.0041 * s;
        lab[i * 3 + 1] = 2.5 * (1.9780 * l - 2.4286 * m + 0.4506 * s);
        lab[i * 3 + 2] = 2.5 * (0.0259 * l + 0.7828 * m - 0.8087 * s);
    }
    return lab;
}

// Running totals, so that the sum over any rectangle takes four lookups.
function totals(value, w, h) {
    const t = new Float64Array((w + 1) * (h + 1));
    for (let y = 0; y < h; ++y) {
        let row = 0;
        for (let x = 0; x < w; ++x) {
            row += value(y * w + x);
            t[(y + 1) * (w + 1) + x + 1] = t[y * (w + 1) + x + 1] + row;
        }
    }
    return t;
}

// Sum and size of the square of reach r around x, y, clipped to the picture.
function square(t, w, h, x, y, r) {
    const x0 = Math.max(0, x - r), x1 = Math.min(w, x + r + 1);
    const y0 = Math.max(0, y - r), y1 = Math.min(h, y + r + 1);
    const s = w + 1;
    return { sum: t[y1 * s + x1] - t[y0 * s + x1] - t[y1 * s + x0] + t[y0 * s + x0],
             size: (x1 - x0) * (y1 - y0) };
}

function blur(value, w, h, r) {
    const t = totals(value, w, h);
    const out = new Float64Array(w * h);
    for (let y = 0; y < h; ++y) {
        for (let x = 0; x < w; ++x) {
            const s = square(t, w, h, x, y, r);
            out[y * w + x] = s.sum / s.size;
        }
    }
    return out;
}

function edgeMap(lab, w, h) {
    const e = new Float64Array(w * h);
    for (let y = 0; y < h; ++y) {
        for (let x = 0; x < w; ++x) {
            const i = y * w + x;
            for (let c = 0; c < 3; ++c) {
                if (x + 1 < w) {
                    e[i] += Math.abs(lab[(i + 1) * 3 + c] - lab[i * 3 + c]);
                }
                if (y + 1 < h) {
                    e[i] += Math.abs(lab[(i + w) * 3 + c] - lab[i * 3 + c]);
                }
            }
        }
    }
    return blur(i => e[i], w, h, 2);
}

// How well a region mirrors left to right (1 = exactly), and how varied it is.
function mirror(lab, w, x0, x1, y0, y1) {
    const sum = [0, 0, 0];
    let squares = 0, difference = 0;
    for (let y = y0; y < y1; ++y) {
        for (let x = x0; x < x1; ++x) {
            const i = (y * w + x) * 3, j = (y * w + x1 - 1 - (x - x0)) * 3;
            for (let c = 0; c < 3; ++c) {
                const v = lab[i + c];
                sum[c] += v;
                squares += v * v;
                difference += (v - lab[j + c]) * (v - lab[j + c]);
            }
        }
    }
    const size = (x1 - x0) * (y1 - y0);
    const spread = (squares - (sum[0] * sum[0] + sum[1] * sum[1] + sum[2] * sum[2]) / size) / size;
    return { symmetry: 1 - difference / size / (2 * spread + 1e-4), spread: spread };
}

function* findFace(lab, edges, w, h) {
    const half = Math.round(w * 0.21);
    let axis = 0, best = -Infinity;
    for (let x = half + 4; x < w - half - 4; ++x) {
        const m = mirror(lab, w, x - half, x + half + 1, 0, h).symmetry;
        if (m > best) {
            best = m;
            axis = x;
        }
        yield;
    }
    const lower = mirror(lab, w, axis - half, axis + half + 1, Math.floor(h / 2), h);
    const foot = mirror(lab, w, axis - half, axis + half + 1, h - Math.round(h * 0.15), h);
    if (best < 0.6 || lower.symmetry < 0.62 || foot.spread < 0.02) {
        return null;
    }
    // The face is the detailed part near the top of the figure.
    let total = 0, weight = 0;
    for (let y = Math.round(h * 0.09); y < Math.round(h * 0.55); ++y) {
        for (let x = axis - 8; x <= axis + 8; ++x) {
            const v = edges[y * w + x] * edges[y * w + x];
            total += v * y;
            weight += v;
        }
    }
    return { x: (axis + 0.5) / w, y: (total / weight + 0.5) / h, kind: "face" };
}

function median(list) {
    const s = Array.from(list).sort((a, b) => a - b);
    const m = s.length >> 1;
    return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2;
}

function invert(m) {
    const n = m.length;
    const a = m.map((row, i) => row.concat(row.map((_, j) => i === j ? 1 : 0)));
    for (let i = 0; i < n; ++i) {
        let pivot = i;
        for (let r = i + 1; r < n; ++r) {
            if (Math.abs(a[r][i]) > Math.abs(a[pivot][i])) {
                pivot = r;
            }
        }
        const swap = a[i];
        a[i] = a[pivot];
        a[pivot] = swap;
        const d = a[i][i];
        a[i] = a[i].map(v => v / d);
        for (let r = 0; r < n; ++r) {
            if (r !== i) {
                const k = a[r][i];
                a[r] = a[r].map((v, j) => v - k * a[i][j]);
            }
        }
    }
    return a.map(row => row.slice(n));
}

// How unlike the rest of the picture each point is, in colour and texture.
function* rarity(lab, edges, w, h) {
    const n = w * h;
    const features = [edges];
    const middle = [median(edges)];
    for (let c = 0; c < 3; ++c) {
        yield;
        features.push(blur(i => lab[i * 3 + c], w, h, 1));
        middle.push(median(features[c + 1]));
    }
    yield;
    const spread = features.map((f, a) => features.map((g, b) => {
        let sum = 0;
        for (let i = 0; i < n; ++i) {
            sum += (f[i] - middle[a]) * (g[i] - middle[b]);
        }
        return sum / n + (a === b ? 2e-4 : 0);
    }));
    yield;
    const inverse = invert(spread);
    const out = new Float64Array(n);
    for (let i = 0; i < n; ++i) {
        if (i % 1000 === 999) {
            yield;
        }
        let sum = 0;
        for (let a = 0; a < 4; ++a) {
            for (let b = 0; b < 4; ++b) {
                sum += (features[a][i] - middle[a]) * inverse[a][b] * (features[b][i] - middle[b]);
            }
        }
        out[i] = Math.min(5, Math.sqrt(Math.max(0, sum)));
    }
    return out;
}

function* findEmblem(lab, edges, w, h) {
    const rare = yield* rarity(lab, edges, w, h);
    const t = totals(i => rare[i], w, h);
    let best = { score: 0 };
    for (const r of [4, 6, 8, 11, 14]) {
        const leaders = [];
        for (let y = r >> 1; y < h - (r >> 1); ++y) {
            yield;
            for (let x = r; x < w - r; ++x) {
                const inner = square(t, w, h, x, y, r);
                const outer = square(t, w, h, x, y, Math.floor(r * 1.7));
                const around = (outer.sum - inner.sum) / Math.max(1, outer.size - inner.size);
                const dx = (x / w - 0.5) / 0.55, dy = (y / h - 0.5) / 0.4;
                const score = (inner.sum / inner.size - 0.8 * around) * Math.sqrt(r) * Math.exp(-(dx * dx + dy * dy) / 2);
                if (leaders.length < 12 || score > leaders[11].score) {
                    leaders.push({ x: x, y: y, r: r, score: score });
                    leaders.sort((a, b) => b.score - a.score);
                    leaders.length = Math.min(12, leaders.length);
                }
            }
        }
        for (const spot of leaders) { // symmetric shapes are more likely emblems
            yield;
            const m = mirror(lab, w, spot.x - r, spot.x + r + 1, Math.max(0, spot.y - r), Math.min(h, spot.y + r + 1));
            spot.score *= 0.5 + 0.5 * Math.max(0, m.symmetry);
            if (spot.score > best.score) {
                best = spot;
            }
        }
    }
    if (best.score < 3) {
        return null;
    }
    const usual = median(rare);
    const reach = Math.floor(best.r * 1.2);
    return centreOf((x, y) => Math.pow(Math.max(0, rare[y * w + x] - usual), 2) + 1e-6, w, h,
                    Math.max(0, best.x - reach), Math.min(w, best.x + reach + 1),
                    Math.max(0, best.y - reach), Math.min(h, best.y + reach + 1), "emblem");
}

function detailCentre(edges, w, h) {
    const wide = blur(i => edges[i], w, h, 4);
    return centreOf((x, y) => Math.pow(wide[y * w + x], 4) + 1e-12, w, h, 0, w, 0, h, "detail");
}

function centreOf(weight, w, h, x0, x1, y0, y1, kind) {
    let sx = 0, sy = 0, sum = 0;
    for (let y = y0; y < y1; ++y) {
        for (let x = x0; x < x1; ++x) {
            const v = weight(x, y);
            sx += v * x;
            sy += v * y;
            sum += v;
        }
    }
    return { x: (sx / sum + 0.5) / w, y: (sy / sum + 0.5) / h, kind: kind };
}
