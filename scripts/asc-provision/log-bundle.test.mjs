import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";
import { describe, it } from "node:test";

import {
  detectArchiveType,
  downloadLogBundle,
  extractLogBundle,
  inspectLogBundle,
  isSafeArchiveEntry,
  scanExtractedLogs,
} from "./log-bundle.mjs";

const EXPORT_LOG = [
  "=== IDEDistribution.standard.log ===",
  "2026-12-19 12:00:00 +0000 [MT] Running step: IDEDistributionStep",
  "xcodebuild -exportArchive -archivePath FitLog.xcarchive",
  "error: exportArchive Provisioning profile \"iOS Team Store Provisioning Profile: com.acianfrocco.FitLog.Widgets\" doesn't include the com.apple.security.application-groups entitlement.",
  "NSLocalizedDescription = Provisioning profile doesn't include the entitlement.",
  "NSLocalizedRecoverySuggestion = Add group.com.acianfrocco.FitLog.shared to the Widgets profile.",
  "Exporting for App Store Distribution failed",
  "** EXPORT FAILED **",
].join("\n");

function listen(server) {
  return new Promise((resolve) => {
    server.listen(0, "127.0.0.1", () => {
      const address = server.address();
      resolve(`http://127.0.0.1:${address.port}`);
    });
  });
}

function closeServer(server) {
  return new Promise((resolve, reject) => {
    server.close((err) => (err ? reject(err) : resolve()));
  });
}

function makeTempDir() {
  return fs.mkdtempSync(path.join(os.tmpdir(), "asc-log-bundle-test-"));
}

function writeZipFixture(dir) {
  const logsDir = path.join(dir, "payload");
  fs.mkdirSync(path.join(logsDir, "Export"), { recursive: true });
  fs.writeFileSync(path.join(logsDir, "IDEDistribution.standard.log"), EXPORT_LOG);
  fs.writeFileSync(path.join(logsDir, "Export", "xcodebuild-export.log"), EXPORT_LOG);
  fs.writeFileSync(path.join(logsDir, "notes.txt"), "plain notes without the failure headline\nerror: exportArchive still failed\n");
  const zipPath = path.join(dir, "FitLog-logs.zip");
  execFileSync("zip", ["-q", "-r", zipPath, "."], { cwd: logsDir });
  return zipPath;
}

describe("LOG_BUNDLE download", () => {
  it("downloads a pre-signed URL without sending an Authorization header", async () => {
    const requests = [];
    const payload = Buffer.from("PK\x03\x04fake-zip-bytes");
    const server = http.createServer((req, res) => {
      requests.push({
        method: req.method,
        url: req.url,
        authorization: req.headers.authorization,
        headers: req.headers,
      });
      res.writeHead(200, {
        "Content-Type": "application/zip",
        "Content-Length": String(payload.length),
      });
      res.end(payload);
    });
    const base = await listen(server);
    try {
      const buffer = await downloadLogBundle(`${base}/presigned/log-bundle.zip?sig=abc`);
      assert.equal(Buffer.compare(buffer, payload), 0);
      assert.equal(requests.length, 1);
      assert.equal(requests[0].method, "GET");
      assert.equal(requests[0].authorization, undefined);
      assert.equal(Object.hasOwn(requests[0].headers, "authorization"), false);
    } finally {
      await closeServer(server);
    }
  });

  it("surfaces HTTP 403 and 404 without throwing from inspectLogBundle", async () => {
    const server = http.createServer((req, res) => {
      if (req.url === "/missing") {
        res.writeHead(404, { "Content-Type": "text/plain" });
        res.end("not found");
        return;
      }
      res.writeHead(403, { "Content-Type": "text/plain" });
      res.end("forbidden");
    });
    const base = await listen(server);
    try {
      await assert.rejects(
        () => downloadLogBundle(`${base}/forbidden`),
        /HTTP 403 downloading LOG_BUNDLE/
      );
      const forbidden = await inspectLogBundle([
        {
          attributes: {
            fileName: "logs.zip",
            fileType: "LOG_BUNDLE",
            downloadUrl: `${base}/forbidden`,
          },
        },
      ]);
      assert.equal(forbidden.ok, false);
      assert.match(forbidden.text, /HTTP 403 downloading LOG_BUNDLE/);

      const missing = await inspectLogBundle([
        {
          attributes: {
            fileName: "logs.zip",
            fileType: "LOG_BUNDLE",
            downloadUrl: `${base}/missing`,
          },
        },
      ]);
      assert.equal(missing.ok, false);
      assert.match(missing.text, /HTTP 404 downloading LOG_BUNDLE/);
    } finally {
      await closeServer(server);
    }
  });

  it("times out a hung download", async () => {
    const server = http.createServer(() => {
      // Leave the request open until the client aborts.
    });
    const base = await listen(server);
    try {
      await assert.rejects(
        () => downloadLogBundle(`${base}/hang`, { timeoutMs: 50 }),
        /LOG_BUNDLE download timed out after 50ms/
      );
    } finally {
      await closeServer(server);
    }
  });
});

describe("LOG_BUNDLE extraction and export error lines", () => {
  it("detects ZIP magic bytes and extracts IDEDistribution / exportArchive errors", async () => {
    const dir = makeTempDir();
    try {
      const zipPath = writeZipFixture(dir);
      const zipBytes = fs.readFileSync(zipPath);
      assert.equal(detectArchiveType(zipBytes, "FitLog-logs.zip"), "zip");
      assert.equal(zipBytes.subarray(0, 4).toString("binary"), "PK\u0003\u0004");

      const extractDir = path.join(dir, "extracted");
      fs.mkdirSync(extractDir);
      extractLogBundle(zipPath, extractDir, "FitLog-logs.zip");
      const scanned = scanExtractedLogs(extractDir);
      assert.equal(scanned.matchingFiles.includes("IDEDistribution.standard.log"), true);
      assert.equal(scanned.matchingFiles.some((name) => name.includes("xcodebuild-export.log")), true);
      const combined = scanned.blocks
        .flatMap((block) => block.lines.map((item) => item.text))
        .join("\n");
      assert.match(combined, /xcodebuild -exportArchive/);
      assert.match(combined, /IDEDistribution/);
      assert.match(combined, /Exporting for App Store Distribution failed/);
      assert.match(combined, /group.com.acianfrocco.FitLog.shared/);
    } finally {
      fs.rmSync(dir, { recursive: true, force: true });
    }
  });

  it("downloads, extracts, and prints export errors end to end", async () => {
    const dir = makeTempDir();
    const zipPath = writeZipFixture(dir);
    const zipBytes = fs.readFileSync(zipPath);
    const server = http.createServer((req, res) => {
      assert.equal(req.headers.authorization, undefined);
      res.writeHead(200, {
        "Content-Type": "application/zip",
        "Content-Length": String(zipBytes.length),
      });
      res.end(zipBytes);
    });
    const base = await listen(server);
    try {
      const result = await inspectLogBundle([
        {
          attributes: {
            fileName: "FitLog-logs.zip",
            fileType: "LOG_BUNDLE",
            fileSize: zipBytes.length,
            downloadUrl: `${base}/FitLog-logs.zip`,
          },
        },
      ]);
      assert.equal(result.ok, true);
      assert.match(result.text, /Downloaded: FitLog-logs.zip fileType=LOG_BUNDLE/);
      assert.match(result.text, /IDEDistribution.standard.log/);
      assert.match(result.text, /Exporting for App Store Distribution failed/);
      assert.match(result.text, /xcodebuild -exportArchive/);
      assert.doesNotMatch(result.text, /downloadUrl/);
    } finally {
      await closeServer(server);
      fs.rmSync(dir, { recursive: true, force: true });
    }
  });

  it("scans a plain-text log artifact whose name has no .log extension", async () => {
    const payload = Buffer.from(EXPORT_LOG);
    const server = http.createServer((req, res) => {
      assert.equal(req.headers.authorization, undefined);
      res.writeHead(200, {
        "Content-Type": "text/plain",
        "Content-Length": String(payload.length),
      });
      res.end(payload);
    });
    const base = await listen(server);
    try {
      const result = await inspectLogBundle([
        {
          attributes: {
            fileName: "logs",
            fileType: "OTHER",
            fileSize: payload.length,
            downloadUrl: `${base}/logs`,
          },
        },
      ]);
      assert.equal(result.ok, true);
      assert.match(result.text, /Downloaded: logs /);
      assert.match(result.text, /  - logs/);
      assert.match(result.text, /Exporting for App Store Distribution failed/);
      assert.match(result.text, /xcodebuild -exportArchive/);
    } finally {
      await closeServer(server);
    }
  });

  it("does not treat every file under a Logs directory as a log", () => {
    const dir = makeTempDir();
    try {
      const extractDir = path.join(dir, "extracted");
      fs.mkdirSync(path.join(extractDir, "Logs"), { recursive: true });
      fs.writeFileSync(
        path.join(extractDir, "Logs", "IDEDistribution.standard.log"),
        EXPORT_LOG
      );
      fs.writeFileSync(
        path.join(extractDir, "Logs", "Info.plist"),
        "error: exportArchive unrelated plist noise that should not be scanned\n"
      );
      const scanned = scanExtractedLogs(extractDir);
      assert.equal(scanned.matchingFiles.includes("Logs/IDEDistribution.standard.log"), true);
      assert.equal(scanned.matchingFiles.includes("Logs/Info.plist"), false);
    } finally {
      fs.rmSync(dir, { recursive: true, force: true });
    }
  });

  it("prints the IDEDistribution export failure before later lines from a longer log", () => {
    const dir = makeTempDir();
    try {
      const extractDir = path.join(dir, "extracted");
      fs.mkdirSync(extractDir);
      fs.writeFileSync(
        path.join(extractDir, "IDEDistribution.standard.log"),
        "Exporting for App Store Distribution failed\n"
      );
      const longLog = [];
      for (let i = 0; i < 60; i += 1) {
        longLog.push(`noise ${i}`);
      }
      longLog.push("error: exportArchive later high-signal line from a longer log");
      fs.writeFileSync(path.join(extractDir, "xcodebuild-export.log"), `${longLog.join("\n")}\n`);
      const scanned = scanExtractedLogs(extractDir);
      assert.equal(scanned.blocks[0].relativePath, "IDEDistribution.standard.log");
      assert.match(
        scanned.blocks[0].lines.map((item) => item.text).join("\n"),
        /Exporting for App Store Distribution failed/
      );
    } finally {
      fs.rmSync(dir, { recursive: true, force: true });
    }
  });
});

describe("LOG_BUNDLE fail-safe handling", () => {
  it("handles a missing LOG_BUNDLE without throwing", async () => {
      const result = await inspectLogBundle([
      {
        attributes: {
          fileName: "FitLog.ipa",
          fileType: "ARCHIVE_EXPORT",
          downloadUrl: "https://example.invalid/ipa",
        },
      },
      {
        attributes: {
          fileName: "FitLog.xcarchive",
          fileType: "ARCHIVE",
          downloadUrl: "https://example.invalid/archive",
        },
      },
    ]);
    assert.equal(result.ok, false);
    assert.match(result.text, /no LOG_BUNDLE artifact with a downloadUrl was found/);
  });

  it("handles a bad archive without throwing", async () => {
    const server = http.createServer((_req, res) => {
      const body = Buffer.from("PK\x03\x04this-is-not-a-valid-zip");
      res.writeHead(200, {
        "Content-Type": "application/zip",
        "Content-Length": String(body.length),
      });
      res.end(body);
    });
    const base = await listen(server);
    try {
      const result = await inspectLogBundle([
        {
          attributes: {
            fileName: "broken-logs.zip",
            fileType: "LOG_BUNDLE",
            downloadUrl: `${base}/broken-logs.zip`,
          },
        },
      ]);
      assert.equal(result.ok, false);
      assert.match(result.text, /LOG_BUNDLE inspection failed:/);
      assert.match(result.text, /unzip failed:/);
    } finally {
      await closeServer(server);
    }
  });

  it("rejects zip-slip archive entries", () => {
    const extractDir = "/tmp/asc-log-bundle-safe";
    assert.equal(isSafeArchiveEntry("IDEDistribution.standard.log", extractDir), true);
    assert.equal(isSafeArchiveEntry("../escape.log", extractDir), false);
    assert.equal(isSafeArchiveEntry("/etc/passwd", extractDir), false);
  });

  it("refuses to extract a zip that contains a parent-directory entry", () => {
    const dir = makeTempDir();
    try {
      const zipPath = path.join(dir, "slip.zip");
      execFileSync("python3", [
        "-c",
        "import zipfile,sys; z=zipfile.ZipFile(sys.argv[1],'w'); z.writestr('../escape.log','pwned'); z.close()",
        zipPath,
      ]);
      const extractDir = path.join(dir, "extracted");
      fs.mkdirSync(extractDir);
      assert.throws(
        () => extractLogBundle(zipPath, extractDir, "slip.zip"),
        /escapes the extract directory/
      );
      assert.equal(fs.existsSync(path.join(dir, "escape.log")), false);
    } finally {
      fs.rmSync(dir, { recursive: true, force: true });
    }
  });

  it("skips inspection when download_log_bundle is false", async () => {
    const result = await inspectLogBundle([], { enabled: false });
    assert.equal(result.skipped, true);
    assert.match(result.text, /download_log_bundle is false/);
  });
});
