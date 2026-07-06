// Dump every Simple Icons brand as a white-recolored SVG plus a slug->{title,hex}
// metadata file. Consumed by the rasterize + composite steps.
const si = require("simple-icons");
const fs = require("fs");
const path = require("path");

const OUT = process.argv[2] || "/tmp/si_all";
fs.mkdirSync(OUT, { recursive: true });

const meta = {};
let n = 0;
for (const entry of Object.values(si)) {
  if (!entry || !entry.slug || !entry.svg) continue;
  // Recolor the (single-path) mark to white so it reads on a colored tile.
  const svgWhite = entry.svg.replaceAll("<path ", '<path fill="#ffffff" ');
  fs.writeFileSync(path.join(OUT, `${entry.slug}.svg`), svgWhite);
  meta[entry.slug] = { title: entry.title, hex: entry.hex };
  n++;
}
fs.writeFileSync(path.join(OUT, "meta.json"), JSON.stringify(meta));
console.log(`dumped ${n} svgs -> ${OUT}`);
