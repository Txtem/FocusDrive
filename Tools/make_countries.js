// Packt Ländergrenzen für die Trivia-Seite in FocusDrive/Resources/countries.bin.
//
// Quelle: Natural Earth (gemeinfrei), Ländergrenzen 1:10 Mio. in der Fassung mit deutscher Sicht:
// https://github.com/nvkelso/natural-earth-vector/blob/master/geojson/ne_10m_admin_0_countries_deu.geojson
//
// Aufruf: node Tools/make_countries.js <geojson> <ausgabe.bin> [Toleranz in Metern]
const fs = require("fs");
const [input, output, toleranceArg] = process.argv.slice(2);
const tolerance = Number(toleranceArg || 400);
const SCALE = 1e4; // Koordinaten in 0,0001° (ca. 11 m)

// Unbewohnt oder ohne Straßen: kein Land zum Sammeln.
const skip = new Set(["AQ", "UM", "TF", "HM", "GS", "IO", "-99"]);
const names = {
  TW: "Taiwan", CN: "China", CY: "Zypern", MD: "Moldau", KY: "Kaimaninseln", VA: "Vatikanstadt",
  CG: "Republik Kongo", CD: "DR Kongo", FM: "Mikronesien", US: "USA",
};
// Stützpunkte zählen zu dem Land, auf dessen Insel sie liegen.
const fold = { Dekelia: "CY", Akrotiri: "CY", "Guantanamo Bay Naval Base": "CU" };

const key = (p) => p[0] + "," + p[1];
const countries = new Map();
for (const f of JSON.parse(fs.readFileSync(input)).features) {
  const p = f.properties;
  const code = fold[p.NAME_DE] || p.ISO_A2_EH;
  if (skip.has(code)) continue;
  if (!countries.has(code)) countries.set(code, { code, polygons: [] });
  const c = countries.get(code);
  if (p.ISO_A2 === code || (p.ISO_A2 === "-99" && ["FR", "NO", "XK"].includes(code) && !c.name && p.TYPE !== "Dependency") || p.ISO_A2 === "CN-TW") {
    c.name = names[code] || p.NAME_DE;
    c.lon = p.LABEL_X;
    c.lat = p.LABEL_Y;
  }
  const polygons = f.geometry.type === "Polygon" ? [f.geometry.coordinates] : f.geometry.coordinates;
  for (const rings of polygons) {
    c.polygons.push(rings.map((ring) => {
      const points = ring.slice(0, -1).map(([x, y]) => [Math.round(x * SCALE), Math.round(y * SCALE)]);
      return points.filter((q, i) => key(q) !== key(points[(i + 1) % points.length]));
    }).filter((r) => r.length >= 3));
  }
}

// Punkte, an denen sich Grenzverläufe verzweigen, bleiben fest. Die Abschnitte dazwischen werden für
// beide Nachbarn gleich vereinfacht, damit keine Lücken entstehen.
const neighbors = new Map();
const allRings = [...countries.values()].flatMap((c) => c.polygons.flat());
for (const ring of allRings) {
  ring.forEach((q, i) => {
    const pair = [key(ring[(i + ring.length - 1) % ring.length]), key(ring[(i + 1) % ring.length])].sort().join("|");
    const k = key(q);
    if (!neighbors.has(k)) neighbors.set(k, pair);
    else if (neighbors.get(k) !== pair) neighbors.set(k, "fixed");
  });
}

function segmentDistance(p, a, b) {
  const m = 111320 / SCALE;
  const kx = m * Math.cos((a[1] / SCALE) * Math.PI / 180);
  const px = (p[0] - a[0]) * kx, py = (p[1] - a[1]) * m, dx = (b[0] - a[0]) * kx, dy = (b[1] - a[1]) * m;
  const l = dx * dx + dy * dy;
  const t = l > 0 ? Math.max(0, Math.min(1, (px * dx + py * dy) / l)) : 0;
  return Math.hypot(px - t * dx, py - t * dy);
}

function simplify(points) {
  // Richtung vereinheitlichen: Beide Nachbarn müssen exakt dasselbe Ergebnis bekommen.
  const a = key(points[0]), b = key(points[points.length - 1]);
  const reversed = a > b || (a === b && key(points[1]) > key(points[points.length - 2]));
  const line = reversed ? points.slice().reverse() : points;
  const keep = new Set([0, line.length - 1]);
  const stack = [[0, line.length - 1]];
  while (stack.length) {
    const [first, last] = stack.pop();
    let best = 0, index = -1;
    for (let i = first + 1; i < last; i++) {
      const d = segmentDistance(line[i], line[first], line[last]);
      if (d > best) { best = d; index = i; }
    }
    if (best > tolerance) { keep.add(index); stack.push([first, index], [index, last]); }
  }
  const result = line.filter((_, i) => keep.has(i));
  return reversed ? result.reverse() : result;
}

function simplifyRing(ring) {
  let start = ring.findIndex((q) => neighbors.get(key(q)) === "fixed");
  if (start < 0) {
    // Insel oder Enklave: überall derselbe Startpunkt.
    start = ring.reduce((best, q, i) => (key(q) < key(ring[best]) ? i : best), 0);
  }
  const closed = [...ring.slice(start), ...ring.slice(0, start), ring[start]];
  const result = [];
  let arc = [closed[0]];
  for (let i = 1; i < closed.length; i++) {
    arc.push(closed[i]);
    if (i === closed.length - 1 || neighbors.get(key(closed[i])) === "fixed") {
      result.push(...simplify(arc).slice(0, -1));
      arc = [closed[i]];
    }
  }
  return result;
}

function areaKm2(ring) {
  let sum = 0;
  ring.forEach((p, i) => { const q = ring[(i + 1) % ring.length]; sum += p[0] * q[1] - q[0] * p[1]; });
  return Math.abs(sum) / 2 * (111.32 / SCALE) ** 2 * Math.cos((ring[0][1] / SCALE) * Math.PI / 180);
}

let points = 0;
const bytes = [];
const unsigned = (v) => { while (v > 127) { bytes.push((v & 127) | 128); v = Math.floor(v / 128); } bytes.push(v); };
const signed = (v) => unsigned(v < 0 ? -2 * v - 1 : 2 * v);

const list = [...countries.values()].sort((a, b) => a.name.localeCompare(b.name, "de"));
unsigned(list.length);
for (const c of list) {
  const largest = Math.max(...c.polygons.map((p) => areaKm2(p[0])));
  c.polygons = c.polygons
    .filter((p) => areaKm2(p[0]) >= Math.min(2, largest))
    .map((rings) => rings.map((r) => { const s = simplifyRing(r); return s.length >= 3 ? s : r; }));
  bytes.push(...Buffer.from(c.code));
  const name = Buffer.from(c.name);
  unsigned(name.length);
  bytes.push(...name);
  signed(Math.round(c.lat * SCALE));
  signed(Math.round(c.lon * SCALE));
  unsigned(c.polygons.length);
  for (const rings of c.polygons) {
    unsigned(rings.length);
    for (const ring of rings) {
      unsigned(ring.length);
      let x = 0, y = 0;
      for (const q of ring) { signed(q[0] - x); signed(q[1] - y); [x, y] = q; points++; }
    }
  }
}
fs.writeFileSync(output, Buffer.from(bytes));
console.log(`${list.length} Länder und Gebiete, ${points} Punkte, ${bytes.length} Bytes`);

// Stichproben in Grenzstädten.
const inside = (x, y, rings) => rings.reduce((r, ring) => {
  ring.forEach((a, i) => { const b = ring[(i + 1) % ring.length]; if ((a[1] > y) !== (b[1] > y) && x < (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]) + a[0]) r = !r; });
  return r;
}, false);
const checks = { Strassburg: [48.5734, 7.7521, "FR"], Kehl: [48.5727, 7.8150, "DE"], Basel: [47.5596, 7.5886, "CH"], Weil: [47.5930, 7.6200, "DE"],
  Konstanz: [47.6670, 9.1700, "DE"], Kreuzlingen: [47.6450, 9.1750, "CH"], Salzburg: [47.8095, 13.0550, "AT"], Freilassing: [47.8410, 12.9810, "DE"],
  Goerlitz: [51.1526, 14.9800, "DE"], Zgorzelec: [51.1500, 15.0150, "PL"], FrankfurtOder: [52.3420, 14.5350, "DE"], Aachen: [50.7753, 6.0839, "DE"],
  Vaduz: [47.1410, 9.5209, "LI"], Monaco: [43.7384, 7.4246, "MC"], Vatikan: [41.9029, 12.4534, "VA"], Simferopol: [44.9521, 34.1024, "UA"],
  Fulda: [50.5546, 9.6840, "DE"], Maseru: [-29.3100, 27.5000, "LS"], Fidschi: [-17.8, 178.0, "FJ"], Nikosia_Nord: [35.2500, 33.3500, "CY"], Luxemburg: [49.6116, 6.1319, "LU"], Pristina: [42.6629, 21.1655, "XK"] };
for (const [n, [lat, lon, want]] of Object.entries(checks)) {
  const got = list.filter((c) => c.polygons.some((p) => inside(lon * SCALE, lat * SCALE, p))).map((c) => c.code).join("+") || "–";
  console.log(got === want ? "ok " : "!! ", n, got, want);
}
if (list.some((c) => !c.name)) console.log("ohne Namen:", list.filter((c) => !c.name).map((c) => c.code));
