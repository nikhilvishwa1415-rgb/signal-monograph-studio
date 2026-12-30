#!/usr/bin/env node
/**
 * Deterministic headless Chromium renderer for Signal Monograph smoke-test demo.
 * Serves demo/index.html + local system Google Fonts (/fonts/*) over 127.0.0.1:0,
 * verifies all 4 required font families load cleanly, pipes 1920x1080 PNG frames
 * straight into FFmpeg (H.264 yuv420p @ 30 fps) muxed with mastered 48 kHz WAV.
 *
 * Usage: NODE_PATH="$LIB/node_modules" node render.mjs <audio_wav> <timings_json> <out_mp4> <out_poster_jpg>
 */
import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import { spawn } from "node:child_process";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";

const require = createRequire(import.meta.url);
const { chromium } = require("playwright-core");

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const [audioWav, timingsPath, outMp4, outPoster] = process.argv.slice(2);
if (!audioWav || !timingsPath || !outMp4 || !outPoster) {
  console.error("Usage: node render.mjs <audio_wav> <timings_json> <out_mp4> <out_poster_jpg>");
  process.exit(1);
}

const FONT_DIR = process.env.SM_FONT_DIR || "/home/antigravity/.local/share/fonts/signal-monograph";
const FFMPEG = process.env.FFMPEG || "/usr/local/bin/ffmpeg";
const FPS = 30;
const WIDTH = 1920;
const HEIGHT = 1080;
const POSTER_T = 3.15; // Crisp Parchment + Amber highlighter wipe + floating Signal Disc card

const timings = JSON.parse(fs.readFileSync(timingsPath, "utf8"));
const DURATION = Number(timings.duration_s || 8.6);
const TOTAL_FRAMES = Math.round(DURATION * FPS);

const MIME = {
  ".html": "text/html; charset=utf-8",
  ".ttf": "font/ttf",
  ".js": "application/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".svg": "image/svg+xml",
};

function startServer() {
  return new Promise((resolve) => {
    const server = http.createServer((req, res) => {
      const urlPath = (req.url || "/").split("?")[0];
      if (urlPath === "/" || urlPath === "/index.html") {
        const html = fs.readFileSync(path.join(__dirname, "index.html"));
        res.writeHead(200, { "Content-Type": MIME[".html"] });
        res.end(html);
        return;
      }
      if (urlPath.startsWith("/fonts/")) {
        const fname = path.basename(urlPath);
        const fp = path.join(FONT_DIR, fname);
        if (fs.existsSync(fp)) {
          res.writeHead(200, { "Content-Type": MIME[".ttf"], "Cache-Control": "no-store" });
          fs.createReadStream(fp).pipe(res);
          return;
        }
      }
      res.writeHead(404);
      res.end("Not found");
    });
    server.listen(0, "127.0.0.1", () => {
      const addr = server.address();
      resolve({ server, port: addr.port });
    });
  });
}

async function main() {
  const { server, port } = await startServer();
  let browser;
  try {
    browser = await chromium.launch({
      headless: true,
      args: [
        "--no-sandbox",
        "--disable-setuid-sandbox",
        "--disable-dev-shm-usage",
        "--font-render-hinting=none",
        "--force-color-profile=srgb",
      ],
    });
    const page = await browser.newPage({
      viewport: { width: WIDTH, height: HEIGHT },
      deviceScaleFactor: 1,
    });
    await page.addInitScript((tObj) => {
      window.__TIMINGS__ = tObj;
    }, timings);

    await page.goto(`http://127.0.0.1:${port}/`, { waitUntil: "load" });
    const loadedFonts = await page.evaluate(() => window.__verifyFonts());
    console.log("Loaded fonts:", loadedFonts.join(", "));
    for (const fam of ["Inter", "Instrument Serif", "Barlow Condensed", "JetBrains Mono"]) {
      if (!loadedFonts.some((f) => f.includes(fam))) {
        throw new Error(`Required font family not loaded in Chromium: ${fam}`);
      }
    }

    fs.mkdirSync(path.dirname(outMp4), { recursive: true });
    fs.mkdirSync(path.dirname(outPoster), { recursive: true });

    // Pipe raw PNG frames into static FFmpeg -> H.264 yuv420p + 48 kHz stereo AAC
    const ffArgs = [
      "-y", "-hide_banner", "-loglevel", "error",
      "-f", "image2pipe", "-vcodec", "png", "-r", String(FPS), "-i", "-",
      "-i", audioWav,
      "-c:v", "libx264", "-preset", "medium", "-crf", "17", "-pix_fmt", "yuv420p",
      "-r", String(FPS), "-fps_mode", "cfr",
      "-c:a", "aac", "-b:a", "256k", "-ar", "48000", "-ac", "2",
      "-shortest", "-movflags", "+faststart",
      outMp4,
    ];
    const ff = spawn(FFMPEG, ffArgs, { stdio: ["pipe", "inherit", "inherit"] });
    const ffDone = new Promise((resolve, reject) => {
      ff.on("error", reject);
      ff.on("close", (code) => {
        if (code === 0) resolve();
        else reject(new Error(`ffmpeg exited with code ${code}`));
      });
    });

    const t0 = Date.now();
    const posterFrame = Math.round(POSTER_T * FPS);
    let posterPng = null;

    for (let i = 0; i < TOTAL_FRAMES; i++) {
      const t = i / FPS;
      await page.evaluate((ts) => window.renderFrame(ts), t);
      const buf = await page.screenshot({ type: "png", animations: "allow" });
      if (i === posterFrame) posterPng = buf;
      if (!ff.stdin.write(buf)) {
        await new Promise((r) => ff.stdin.once("drain", r));
      }
      if ((i + 1) % 60 === 0 || i === TOTAL_FRAMES - 1) {
        console.log(`Rendered ${i + 1}/${TOTAL_FRAMES} frames (${((Date.now() - t0) / 1000).toFixed(1)}s)`);
      }
    }
    ff.stdin.end();
    await ffDone;

    // Export high-quality JPEG poster directly from the exact rendered hero PNG
    if (posterPng) {
      const tmpPng = `${outPoster}.tmp.png`;
      fs.writeFileSync(tmpPng, posterPng);
      const pConv = spawn(FFMPEG, [
        "-y", "-hide_banner", "-loglevel", "error",
        "-i", tmpPng, "-q:v", "2", outPoster,
      ], { stdio: "inherit" });
      await new Promise((resolve, reject) => {
        pConv.on("close", (code) => (code === 0 ? resolve() : reject(new Error(`poster ffmpeg exited ${code}`))));
      });
      fs.unlinkSync(tmpPng);
    }

    console.log(`Done: ${outMp4} (${TOTAL_FRAMES} frames, ${DURATION.toFixed(2)}s @ ${FPS}fps) + ${outPoster}`);
  } finally {
    if (browser) await browser.close();
    server.close();
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
