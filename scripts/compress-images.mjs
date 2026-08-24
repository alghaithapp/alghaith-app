import fs from 'fs';
import path from 'path';
import { createRequire } from 'module';
import { fileURLToPath } from 'url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rootDir = path.resolve(__dirname, '..');
const require = createRequire(path.join(rootDir, 'backend', 'package.json'));
const sharp = require('sharp');

const IMAGES_DIR = path.join(rootDir, 'assets', 'images');
/** Category tiles are small on phone; 512 covers 2–3× density. */
const MAX_DIMENSION = 512;
const MIN_BYTES_TO_PROCESS = 30 * 1024;
const JPEG_QUALITY = 78;

const exts = new Set(['.png', '.jpg', '.jpeg', '.webp']);

function formatBytes(n) {
  if (n < 1024) return `${n} B`;
  if (n < 1024 * 1024) return `${(n / 1024).toFixed(1)} KB`;
  return `${(n / (1024 * 1024)).toFixed(2)} MB`;
}

function resizedPipeline(filePath, w, h, maxSide) {
  let pipeline = sharp(filePath, { failOn: 'none' }).rotate();
  if (maxSide > MAX_DIMENSION) {
    pipeline = pipeline.resize({
      width: w >= h ? MAX_DIMENSION : undefined,
      height: h > w ? MAX_DIMENSION : undefined,
      fit: 'inside',
      withoutEnlargement: true,
    });
  }
  return pipeline;
}

async function compressFile(filePath) {
  const before = fs.statSync(filePath).size;
  if (before < MIN_BYTES_TO_PROCESS) {
    return { skipped: true, reason: 'small', before };
  }

  const ext = path.extname(filePath).toLowerCase();
  const meta = await sharp(filePath, { failOn: 'none' }).metadata();
  const w = meta.width ?? 0;
  const h = meta.height ?? 0;
  const maxSide = Math.max(w, h);
  const hasAlpha = Boolean(meta.hasAlpha);
  const tmp = `${filePath}.compress.tmp`;
  const pipeline = resizedPipeline(filePath, w, h, maxSide);

  if (ext === '.png') {
    // Keep PNG for alpha. Opaque PNGs: try palette PNG (same path, no dart changes).
    await pipeline
      .png({
        compressionLevel: 9,
        effort: 10,
        palette: true,
        quality: hasAlpha ? 85 : 78,
        colors: hasAlpha ? 192 : 128,
      })
      .toFile(tmp);
  } else if (ext === '.jpg' || ext === '.jpeg') {
    await pipeline
      .jpeg({ quality: JPEG_QUALITY, mozjpeg: true, progressive: true })
      .toFile(tmp);
  } else if (ext === '.webp') {
    await pipeline.webp({ quality: 78, effort: 6 }).toFile(tmp);
  } else {
    return { skipped: true, reason: 'ext', before };
  }

  const after = fs.statSync(tmp).size;
  if (after >= before * 0.98) {
    fs.unlinkSync(tmp);
    return { skipped: true, reason: 'no_gain', before, after };
  }

  fs.renameSync(tmp, filePath);
  return { skipped: false, before, after, w, h, maxSide };
}

async function main() {
  if (!fs.existsSync(IMAGES_DIR)) {
    console.error('Missing', IMAGES_DIR);
    process.exit(1);
  }

  const files = fs
    .readdirSync(IMAGES_DIR)
    .filter((f) => exts.has(path.extname(f).toLowerCase()))
    .map((f) => path.join(IMAGES_DIR, f))
    .sort();

  let totalBefore = 0;
  let totalAfter = 0;
  let compressed = 0;
  let skipped = 0;

  console.log(`Compressing ${files.length} files → max ${MAX_DIMENSION}px`);

  for (const filePath of files) {
    try {
      const r = await compressFile(filePath);
      if (r.skipped) {
        skipped++;
        totalBefore += r.before;
        totalAfter += r.before;
        continue;
      }
      compressed++;
      totalBefore += r.before;
      totalAfter += r.after;
      const pct = (((r.before - r.after) / r.before) * 100).toFixed(0);
      console.log(
        `${path.basename(filePath)}: ${formatBytes(r.before)} → ${formatBytes(r.after)} (-${pct}%)`,
      );
    } catch (err) {
      console.error(`${path.basename(filePath)}: ERROR ${err.message}`);
    }
  }

  const saved = totalBefore - totalAfter;
  const pct = totalBefore > 0 ? ((saved / totalBefore) * 100).toFixed(1) : '0';
  console.log('---');
  console.log(
    `Files: ${files.length} | compressed: ${compressed} | skipped: ${skipped}`,
  );
  console.log(
    `Total: ${formatBytes(totalBefore)} → ${formatBytes(totalAfter)} (saved ${formatBytes(saved)}, -${pct}%)`,
  );
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
