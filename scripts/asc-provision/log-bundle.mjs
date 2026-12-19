/**
 * Download and inspect an Xcode Cloud LOG_BUNDLE artifact.
 * Uses Node built-ins only. Artifact downloadUrl values are pre-signed, so
 * this module never sends an Authorization header.
 */

import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";

import {
  LOG_BUNDLE_DOWNLOAD_TIMEOUT_MS,
  LOG_BUNDLE_MAX_BYTES,
  LOG_BUNDLE_MAX_SCAN_FILE_BYTES,
  artifactDownloadUrl,
  artifactFileName,
  collectExportErrorBlocks,
  fileNameLooksLikeLog,
  formatLogBundleInspection,
  logFileScanRank,
  selectLogBundleArtifact,
  shouldScanLogFile,
} from "./logic.mjs";

const ZIP_MAGIC = Buffer.from([0x50, 0x4b, 0x03, 0x04]);
const ZIP_EMPTY_MAGIC = Buffer.from([0x50, 0x4b, 0x05, 0x06]);
const GZIP_MAGIC = Buffer.from([0x1f, 0x8b]);

export function detectArchiveType(buffer, fileName = "") {
  const bytes = Buffer.isBuffer(buffer) ? buffer : Buffer.from(buffer || []);
  const name = String(fileName || "").toLowerCase();
  if (
    (bytes.length >= 4 && bytes.subarray(0, 4).equals(ZIP_MAGIC))
    || (bytes.length >= 4 && bytes.subarray(0, 4).equals(ZIP_EMPTY_MAGIC))
    || name.endsWith(".zip")
  ) {
    return "zip";
  }
  if (
    (bytes.length >= 2 && bytes.subarray(0, 2).equals(GZIP_MAGIC))
    || name.endsWith(".tgz")
    || name.endsWith(".tar.gz")
    || name.endsWith(".gz")
  ) {
    return "gzip";
  }
  if (bytes.length >= 262 && bytes.subarray(257, 262).toString("ascii") === "ustar") {
    return "tar";
  }
  if (name.endsWith(".tar")) return "tar";
  return "text";
}

export function isSafeArchiveEntry(entry, extractDir) {
  const raw = String(entry || "");
  if (!raw || raw.includes("\0")) return false;
  const normalized = raw.replace(/\\/g, "/");
  if (normalized.startsWith("/") || /^[a-zA-Z]:/.test(normalized)) return false;
  const parts = normalized.split("/");
  if (parts.some((part) => part === "..")) return false;
  const resolved = path.resolve(extractDir, normalized);
  const root = path.resolve(extractDir);
  return resolved === root || resolved.startsWith(`${root}${path.sep}`);
}

function runArchiveTool(binary, args) {
  try {
    return execFileSync(binary, args, {
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
      maxBuffer: 16 * 1024 * 1024,
    });
  } catch (err) {
    if (err?.code === "ENOENT") {
      throw new Error(`${binary} is not installed or not on PATH`);
    }
    const detail = String(err?.stderr || err?.message || err).trim() || "unknown error";
    throw new Error(`${binary} failed: ${detail}`);
  }
}

function listArchiveEntries(archiveType, archivePath) {
  if (archiveType === "zip") {
    const listing = runArchiveTool("unzip", ["-Z1", archivePath]);
    return listing.split(/\r?\n/).map((line) => line.trim()).filter(Boolean);
  }
  if (archiveType === "gzip") {
    const listing = runArchiveTool("tar", ["-tzf", archivePath]);
    return listing.split(/\r?\n/).map((line) => line.trim()).filter(Boolean);
  }
  if (archiveType === "tar") {
    const listing = runArchiveTool("tar", ["-tf", archivePath]);
    return listing.split(/\r?\n/).map((line) => line.trim()).filter(Boolean);
  }
  return [];
}

function assertSafeArchiveEntries(entries, extractDir) {
  for (const entry of entries) {
    if (!isSafeArchiveEntry(entry, extractDir)) {
      throw new Error(`Refusing archive entry that escapes the extract directory: ${entry}`);
    }
  }
}

function assertExtractedTreeSafe(extractDir) {
  const root = path.resolve(extractDir);
  const stack = [root];
  while (stack.length > 0) {
    const current = stack.pop();
    const names = fs.readdirSync(current);
    for (const name of names) {
      const full = path.join(current, name);
      const stat = fs.lstatSync(full);
      const resolved = path.resolve(full);
      if (resolved !== root && !resolved.startsWith(`${root}${path.sep}`)) {
        throw new Error(`Extracted path escaped the temporary directory: ${full}`);
      }
      if (stat.isSymbolicLink()) {
        const target = fs.readlinkSync(full);
        const resolvedTarget = path.resolve(path.dirname(full), target);
        if (resolvedTarget !== root && !resolvedTarget.startsWith(`${root}${path.sep}`)) {
          throw new Error(`Refusing symlink that escapes the extract directory: ${full}`);
        }
        continue;
      }
      if (stat.isDirectory()) stack.push(full);
    }
  }
}

export function extractLogBundle(archivePath, extractDir, fileName = "") {
  const buffer = fs.readFileSync(archivePath);
  const archiveType = detectArchiveType(buffer, fileName);
  if (archiveType === "text") {
    const base = path.basename(fileName) || "log-bundle.txt";
    const destName = shouldScanLogFile(base) || fileNameLooksLikeLog(base)
      ? base
      : `${base}.txt`;
    const dest = path.join(extractDir, destName);
    fs.writeFileSync(dest, buffer);
    return { archiveType, files: [dest] };
  }

  const entries = listArchiveEntries(archiveType, archivePath);
  assertSafeArchiveEntries(entries, extractDir);

  if (archiveType === "zip") {
    runArchiveTool("unzip", ["-q", "-o", archivePath, "-d", extractDir]);
  } else if (archiveType === "gzip") {
    runArchiveTool("tar", ["-xzf", archivePath, "-C", extractDir]);
  } else {
    runArchiveTool("tar", ["-xf", archivePath, "-C", extractDir]);
  }

  assertExtractedTreeSafe(extractDir);
  return { archiveType, files: listExtractedFiles(extractDir) };
}

export function listExtractedFiles(extractDir) {
  const files = [];
  const root = path.resolve(extractDir);
  const stack = [root];
  while (stack.length > 0) {
    const current = stack.pop();
    for (const name of fs.readdirSync(current)) {
      const full = path.join(current, name);
      const stat = fs.lstatSync(full);
      if (stat.isSymbolicLink()) continue;
      if (stat.isDirectory()) {
        stack.push(full);
        continue;
      }
      if (stat.isFile()) files.push(full);
    }
  }
  return files.sort();
}

function looksLikeText(buffer) {
  const sample = buffer.subarray(0, Math.min(buffer.length, 1024));
  if (sample.includes(0)) return false;
  return true;
}

export function scanExtractedLogs(extractDir) {
  const extracted = listExtractedFiles(extractDir).map((full) => ({
    full,
    relativePath: path.relative(extractDir, full).split(path.sep).join("/"),
  }));
  let files = extracted
    .filter((item) => shouldScanLogFile(item.relativePath))
    .sort((a, b) => {
      const rank = logFileScanRank(a.relativePath) - logFileScanRank(b.relativePath);
      return rank !== 0 ? rank : a.relativePath.localeCompare(b.relativePath);
    });
  if (files.length === 0) {
    files = extracted.filter((item) => {
      try {
        const buffer = fs.readFileSync(item.full);
        return buffer.length <= LOG_BUNDLE_MAX_SCAN_FILE_BYTES && looksLikeText(buffer);
      } catch {
        return false;
      }
    });
  }

  const matchingFiles = files.map((item) => item.relativePath);
  const blocks = [];
  const seen = new Set();
  for (const file of files) {
    const stat = fs.statSync(file.full);
    if (stat.size > LOG_BUNDLE_MAX_SCAN_FILE_BYTES) continue;
    const buffer = fs.readFileSync(file.full);
    if (!looksLikeText(buffer)) continue;
    const text = buffer.toString("utf8");
    for (const block of collectExportErrorBlocks(text, { relativePath: file.relativePath })) {
      if (seen.has(block.fingerprint)) continue;
      seen.add(block.fingerprint);
      blocks.push(block);
    }
  }
  blocks.sort((a, b) => {
    const priority = (a.priority ?? 3) - (b.priority ?? 3);
    if (priority !== 0) return priority;
    const rank = logFileScanRank(a.relativePath) - logFileScanRank(b.relativePath);
    if (rank !== 0) return rank;
    const pathOrder = String(a.relativePath || "").localeCompare(String(b.relativePath || ""));
    if (pathOrder !== 0) return pathOrder;
    return b.endLine - a.endLine;
  });
  return { matchingFiles, blocks };
}

export async function downloadLogBundle(url, {
  fetchImpl = fetch,
  timeoutMs = LOG_BUNDLE_DOWNLOAD_TIMEOUT_MS,
  maxBytes = LOG_BUNDLE_MAX_BYTES,
} = {}) {
  if (!url || typeof url !== "string") {
    throw new Error("LOG_BUNDLE downloadUrl is empty");
  }
  let parsed;
  try {
    parsed = new URL(url);
  } catch {
    throw new Error(`LOG_BUNDLE downloadUrl is not a valid URL`);
  }
  const localHttp = parsed.protocol === "http:"
    && (parsed.hostname === "127.0.0.1" || parsed.hostname === "localhost");
  if (parsed.protocol !== "https:" && !localHttp) {
    throw new Error(`Refusing LOG_BUNDLE download from ${parsed.protocol}//${parsed.hostname}`);
  }

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const response = await fetchImpl(url, {
      method: "GET",
      redirect: "follow",
      signal: controller.signal,
    });
    if (!response.ok) {
      throw new Error(`HTTP ${response.status} downloading LOG_BUNDLE`);
    }
    const contentLength = Number(response.headers.get("content-length"));
    if (Number.isFinite(contentLength) && contentLength > maxBytes) {
      throw new Error(`LOG_BUNDLE exceeds max size of ${maxBytes} bytes`);
    }

    if (!response.body || typeof response.body.getReader !== "function") {
      const buffer = Buffer.from(await response.arrayBuffer());
      if (buffer.length > maxBytes) {
        throw new Error(`LOG_BUNDLE exceeds max size of ${maxBytes} bytes`);
      }
      return buffer;
    }

    const reader = response.body.getReader();
    const chunks = [];
    let total = 0;
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      total += value.byteLength;
      if (total > maxBytes) {
        try {
          await reader.cancel();
        } catch {
          // Ignore cancel errors after the size cap is hit.
        }
        throw new Error(`LOG_BUNDLE exceeds max size of ${maxBytes} bytes`);
      }
      chunks.push(Buffer.from(value));
    }
    return Buffer.concat(chunks, total);
  } catch (err) {
    if (err?.name === "AbortError") {
      throw new Error(`LOG_BUNDLE download timed out after ${timeoutMs}ms`);
    }
    throw err;
  } finally {
    clearTimeout(timer);
  }
}

/**
 * Read-only LOG_BUNDLE inspection. Never throws: failures are returned in
 * the formatted text so the rest of the diagnostics can continue.
 */
export async function inspectLogBundle(artifacts, {
  enabled = true,
  fetchImpl = fetch,
  timeoutMs = LOG_BUNDLE_DOWNLOAD_TIMEOUT_MS,
  maxBytes = LOG_BUNDLE_MAX_BYTES,
} = {}) {
  if (!enabled) {
    return {
      ok: true,
      skipped: true,
      text: formatLogBundleInspection({
        skippedReason: "Skipping LOG_BUNDLE download because download_log_bundle is false.",
      }),
    };
  }

  const artifact = selectLogBundleArtifact(artifacts);
  if (!artifact) {
    return {
      ok: false,
      skipped: false,
      text: formatLogBundleInspection({
        error: "no LOG_BUNDLE artifact with a downloadUrl was found.",
      }),
    };
  }

  const downloadUrl = artifactDownloadUrl(artifact);
  const fileName = artifactFileName(artifact) || "log-bundle";
  let tmpDir = null;
  try {
    const buffer = await downloadLogBundle(downloadUrl, { fetchImpl, timeoutMs, maxBytes });
    tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "asc-log-bundle-"));
    const archiveName = path.basename(fileName) || "log-bundle.bin";
    const archivePath = path.join(tmpDir, archiveName);
    const extractDir = path.join(tmpDir, "extracted");
    fs.mkdirSync(extractDir);
    fs.writeFileSync(archivePath, buffer);
    extractLogBundle(archivePath, extractDir, fileName);
    const scanned = scanExtractedLogs(extractDir);
    return {
      ok: true,
      skipped: false,
      artifact,
      downloadedBytes: buffer.length,
      matchingFiles: scanned.matchingFiles,
      blocks: scanned.blocks,
      text: formatLogBundleInspection({
        artifact,
        downloadedBytes: buffer.length,
        matchingFiles: scanned.matchingFiles,
        blocks: scanned.blocks,
      }),
    };
  } catch (err) {
    const message = err?.message || String(err);
    return {
      ok: false,
      skipped: false,
      artifact,
      text: formatLogBundleInspection({ error: message }),
    };
  } finally {
    if (tmpDir) {
      fs.rmSync(tmpDir, { recursive: true, force: true });
    }
  }
}
