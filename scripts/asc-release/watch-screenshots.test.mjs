import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import zlib from "node:zlib";
import { describe, it } from "node:test";

import {
  WATCH_SCREENSHOT_DISPLAY_TYPE,
  WATCH_SCREENSHOT_HEIGHT,
  WATCH_SCREENSHOT_SUBDIR,
  WATCH_SCREENSHOT_WIDTH,
  formatScreenshotPlan,
  planScreenshotSync,
  planWatchScreenshotSync,
  pngHasAlphaChannel,
  validateWatchScreenshotPng,
  watchScreenshotDirectory,
} from "./logic.mjs";

function crc32(buffer) {
  let crc = 0xffffffff;
  for (const byte of buffer) {
    crc ^= byte;
    for (let i = 0; i < 8; i += 1) {
      crc = (crc >>> 1) ^ (crc & 1 ? 0xedb88320 : 0);
    }
  }
  return (crc ^ 0xffffffff) >>> 0;
}

function pngChunk(type, data) {
  const typeBuf = Buffer.from(type, "ascii");
  const length = Buffer.alloc(4);
  length.writeUInt32BE(data.length);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(Buffer.concat([typeBuf, data])));
  return Buffer.concat([length, typeBuf, data, crc]);
}

function makePng(width, height, { colorType = 2, bitDepth = 8, extraChunks = [] } = {}) {
  const bytesPerPixel = colorType === 6 ? 4 : colorType === 4 ? 2 : colorType === 2 ? 3 : 1;
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = bitDepth;
  ihdr[9] = colorType;
  const raw = Buffer.alloc(1 + width * height * bytesPerPixel);
  const deflated = zlib.deflateSync(raw);
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    pngChunk("IHDR", ihdr),
    ...extraChunks,
    pngChunk("IDAT", deflated),
    pngChunk("IEND", Buffer.alloc(0)),
  ]);
}

function withFixtureDir(fn) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "asc-watch-shots-"));
  try {
    return fn(dir);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

function seedIphoneCapture(dir, name = "01-iphone.png") {
  fs.writeFileSync(path.join(dir, name), makePng(1320, 2868));
}

describe("Apple Watch screenshot dry-run planning", () => {
  it("accepts valid 422x514 opaque PNGs in watch/", () => {
    withFixtureDir((dir) => {
      seedIphoneCapture(dir);
      const watchDir = path.join(dir, WATCH_SCREENSHOT_SUBDIR);
      fs.mkdirSync(watchDir);
      fs.writeFileSync(path.join(watchDir, "02-complications.png"), makePng(422, 514));
      fs.writeFileSync(path.join(watchDir, "01-session.png"), makePng(422, 514));
      const iphone = planScreenshotSync({ directory: dir, displayType: "AUTO" });
      assert.equal(iphone.ok, true, iphone.errors.join("; "));
      const watch = planWatchScreenshotSync({ directory: dir, iphoneDirectory: iphone.plan.directory });
      assert.equal(watch.ok, true, watch.errors?.join("; "));
      assert.equal(watch.skipped, false);
      assert.equal(watch.plan.displayType, WATCH_SCREENSHOT_DISPLAY_TYPE);
      assert.equal(watch.plan.directory, watchDir);
      assert.deepEqual(
        watch.plan.screenshots.map((shot) => shot.fileName),
        ["01-session.png", "02-complications.png"]
      );
      assert.equal(watch.plan.screenshots[0].width, WATCH_SCREENSHOT_WIDTH);
      assert.equal(watch.plan.screenshots[0].height, WATCH_SCREENSHOT_HEIGHT);
      const text = formatScreenshotPlan(watch.plan);
      assert.match(text, /APP_WATCH_ULTRA/);
      console.log("\n--- watch screenshot dry-run (valid fixtures) ---\n");
      console.log(text);
    });
  });

  it("accepts valid 410x502 opaque PNGs in watch/ (Ultra and Ultra 2)", () => {
    withFixtureDir((dir) => {
      seedIphoneCapture(dir);
      const watchDir = path.join(dir, WATCH_SCREENSHOT_SUBDIR);
      fs.mkdirSync(watchDir);
      fs.writeFileSync(path.join(watchDir, "01-session.png"), makePng(410, 502));
      const watch = planWatchScreenshotSync({ directory: dir, iphoneDirectory: dir });
      assert.equal(watch.ok, true, watch.errors?.join("; "));
      assert.equal(watch.plan.screenshots[0].width, 410);
      assert.equal(watch.plan.screenshots[0].height, 502);
    });
  });

  it("rejects wrong dimensions with a clear message", () => {
    withFixtureDir((dir) => {
      seedIphoneCapture(dir);
      const watchDir = path.join(dir, WATCH_SCREENSHOT_SUBDIR);
      fs.mkdirSync(watchDir);
      fs.writeFileSync(path.join(watchDir, "01-bad-size.png"), makePng(396, 484));
      const watch = planWatchScreenshotSync({ directory: dir });
      assert.equal(watch.ok, false);
      assert.match(watch.errors.join(" "), /must be 410x502 or 422x514/);
    });
  });

  it("rejects PNGs with an alpha channel (RGBA color type 6)", () => {
    withFixtureDir((dir) => {
      seedIphoneCapture(dir);
      const watchDir = path.join(dir, WATCH_SCREENSHOT_SUBDIR);
      fs.mkdirSync(watchDir);
      fs.writeFileSync(path.join(watchDir, "01-alpha.png"), makePng(422, 514, { colorType: 6 }));
      const watch = planWatchScreenshotSync({ directory: dir });
      assert.equal(watch.ok, false);
      assert.match(watch.errors.join(" "), /alpha channel/);
    });
  });

  it("rejects RGB PNG with a tRNS chunk", () => {
    const buffer = makePng(422, 514, {
      colorType: 2,
      extraChunks: [pngChunk("tRNS", Buffer.from([0xff, 0, 0]))],
    });
    assert.equal(pngHasAlphaChannel(buffer), true);
    const errors = validateWatchScreenshotPng(buffer, "01-trns-rgb.png");
    assert.match(errors.join(" "), /alpha channel/);
    withFixtureDir((dir) => {
      seedIphoneCapture(dir);
      const watchDir = path.join(dir, WATCH_SCREENSHOT_SUBDIR);
      fs.mkdirSync(watchDir);
      fs.writeFileSync(path.join(watchDir, "01-trns-rgb.png"), buffer);
      const watch = planWatchScreenshotSync({ directory: dir });
      assert.equal(watch.ok, false);
      assert.match(watch.errors.join(" "), /alpha channel/);
    });
  });

  it("rejects palette PNG with a tRNS chunk", () => {
    const buffer = makePng(422, 514, {
      colorType: 3,
      extraChunks: [pngChunk("tRNS", Buffer.from([0, 128]))],
    });
    assert.equal(pngHasAlphaChannel(buffer), true);
    const errors = validateWatchScreenshotPng(buffer, "01-trns-palette.png");
    assert.match(errors.join(" "), /alpha channel/);
    withFixtureDir((dir) => {
      seedIphoneCapture(dir);
      const watchDir = path.join(dir, WATCH_SCREENSHOT_SUBDIR);
      fs.mkdirSync(watchDir);
      fs.writeFileSync(path.join(watchDir, "01-trns-palette.png"), buffer);
      const watch = planWatchScreenshotSync({ directory: dir });
      assert.equal(watch.ok, false);
      assert.match(watch.errors.join(" "), /alpha channel/);
    });
  });

  it("rejects RGBA PNG (color type 6) via pngHasAlphaChannel", () => {
    const buffer = makePng(422, 514, { colorType: 6 });
    assert.equal(pngHasAlphaChannel(buffer), true);
    assert.match(validateWatchScreenshotPng(buffer, "01-rgba.png").join(" "), /alpha channel/);
  });

  it("skips when watch/ is missing or empty without failing iPhone planning", () => {
    withFixtureDir((dir) => {
      seedIphoneCapture(dir);
      const iphone = planScreenshotSync({ directory: dir, displayType: "AUTO" });
      assert.equal(iphone.ok, true);
      const missing = planWatchScreenshotSync({ directory: dir, iphoneDirectory: iphone.plan.directory });
      assert.equal(missing.ok, true);
      assert.equal(missing.skipped, true);
      assert.match(missing.skipReason, /skipping Apple Watch upload/);
      assert.equal(watchScreenshotDirectory(iphone.plan.directory), path.join(dir, WATCH_SCREENSHOT_SUBDIR));

      const emptyWatch = path.join(dir, WATCH_SCREENSHOT_SUBDIR);
      fs.mkdirSync(emptyWatch);
      const empty = planWatchScreenshotSync({ directory: dir, iphoneDirectory: iphone.plan.directory });
      assert.equal(empty.ok, true);
      assert.equal(empty.skipped, true);
      assert.match(empty.skipReason, /No watch screenshots/);
      console.log("\n--- watch screenshot dry-run (skipped) ---\n");
      console.log(empty.skipReason);
    });
  });
});