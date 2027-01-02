import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawnSync } from "node:child_process";
import { describe, it } from "node:test";

import {
  buildCheckReport,
  characterCount,
  compareBuildNumbers,
  discoverScreenshots,
  formatCheckReport,
  formatMetadataPlan,
  formatScreenshotPlan,
  isFirstAppStoreRelease,
  md5Hex,
  normalizeBuild,
  normalizeBuilds,
  normalizeVersion,
  parseAppStoreMetadata,
  parseWhatsNew,
  listConfiguredLocales,
  resolveLocaleWhatsNew,
  resolveMetadataLocales,
  validateMetadataLocales,
  planMetadataSync,
  planRelease,
  planScreenshotSync,
  planSubmit,
  readOptions,
  readPngDimensions,
  resolveScreenshotDisplayType,
  interpretScreenshotDeliveryState,
  findLocalization,
  isDuplicateLocaleConflict,
  selectBuild,
  selectEditableAppInfo,
  validateMetadataLimits,
} from "./logic.mjs";
import {
  applyMetadataSync,
  fetchVersionLocalizations,
  upsertWhatsNew,
} from "./sync.mjs";

function build(overrides = {}) {
  return {
    id: "build-1",
    buildNumber: "10",
    uploadedDate: "2026-12-01T00:00:00Z",
    processingState: "VALID",
    expired: false,
    buildAudienceType: "APP_STORE_ELIGIBLE",
    usesNonExemptEncryption: false,
    marketingVersion: "1.0.2",
    platform: "IOS",
    ...overrides,
  };
}

function version(overrides = {}) {
  return {
    id: "ver-1",
    platform: "IOS",
    versionString: "1.0.1",
    releaseType: "AFTER_APPROVAL",
    createdDate: "2026-11-01T00:00:00Z",
    buildId: "build-old",
    appVersionState: "READY_FOR_DISTRIBUTION",
    appStoreState: "READY_FOR_SALE",
    state: "READY_FOR_DISTRIBUTION",
    ...overrides,
  };
}

const NOTES = "## What’s new (release notes) – 1.0.2\n\n```\nBug fixes\n```\n";

describe("compareBuildNumbers", () => {
  it("orders numeric components numerically", () => {
    assert.ok(compareBuildNumbers("9", "10") < 0);
    assert.ok(compareBuildNumbers("1.2.10", "1.2.9") > 0);
    assert.equal(compareBuildNumbers("3", "3"), 0);
  });
});

describe("selectBuild", () => {
  it("picks the newest VALID App Store build", () => {
    const selected = selectBuild([
      build({ id: "old", buildNumber: "9", uploadedDate: "2026-12-01T00:00:00Z" }),
      build({ id: "processing", buildNumber: "12", processingState: "PROCESSING", uploadedDate: "2026-12-03T00:00:00Z" }),
      build({ id: "expired", buildNumber: "11", expired: true, uploadedDate: "2026-12-02T00:00:00Z" }),
      build({ id: "internal", buildNumber: "13", buildAudienceType: "INTERNAL_ONLY", uploadedDate: "2026-12-04T00:00:00Z" }),
      build({ id: "mac", buildNumber: "14", platform: "MAC_OS", uploadedDate: "2026-12-05T00:00:00Z" }),
      build({ id: "newest", buildNumber: "8", uploadedDate: "2026-12-02T00:00:00Z" }),
    ]);
    assert.equal(selected.ok, true);
    assert.equal(selected.build.id, "newest");
  });

  it("breaks uploadedDate ties with the higher build number", () => {
    const selected = selectBuild([
      build({ id: "low", buildNumber: "9", uploadedDate: "2026-12-02T00:00:00Z" }),
      build({ id: "high", buildNumber: "10", uploadedDate: "2026-12-02T00:00:00Z" }),
    ]);
    assert.equal(selected.build.id, "high");
  });

  it("matches an explicit build number and marketing version", () => {
    const builds = [
      build({ id: "other", buildNumber: "4", marketingVersion: "1.0.1" }),
      build({ id: "wanted", buildNumber: "3", marketingVersion: "1.0.2", uploadedDate: "2026-11-01T00:00:00Z" }),
      build({ id: "invalid", buildNumber: "3", marketingVersion: "1.0.2", processingState: "INVALID" }),
    ];
    const selected = selectBuild(builds, { buildNumber: "3", marketingVersion: "1.0.2" });
    assert.equal(selected.build.id, "wanted");
    const wrongVersion = selectBuild(builds, { buildNumber: "3", marketingVersion: "9.0.0" });
    assert.equal(wrongVersion.ok, false);
    assert.match(wrongVersion.reason, /does not belong to marketing version 9.0.0/);
  });

  it("explains why a requested build cannot be attached", () => {
    const result = selectBuild([
      build({ buildNumber: "7", processingState: "PROCESSING" }),
    ], { buildNumber: "7" });
    assert.equal(result.ok, false);
    assert.match(result.reason, /PROCESSING/);
  });
});

describe("normalizeBuild", () => {
  it("reads the marketing version from the included preReleaseVersion", () => {
    const [normalized] = normalizeBuilds(
      [{
        id: "b1",
        attributes: {
          version: "42",
          uploadedDate: "2026-12-18T12:00:00Z",
          processingState: "VALID",
          expired: false,
          buildAudienceType: "APP_STORE_ELIGIBLE",
          usesNonExemptEncryption: false,
        },
        relationships: { preReleaseVersion: { data: { type: "preReleaseVersions", id: "pre-1" } } },
      }],
      [{
        type: "preReleaseVersions",
        id: "pre-1",
        attributes: { version: "1.0.2", platform: "IOS" },
      }]
    );
    assert.equal(normalized.marketingVersion, "1.0.2");
    assert.equal(normalized.buildNumber, "42");
    assert.equal(normalized.processingState, "VALID");
  });

  it("prefers appVersionState and keeps the legacy appStoreState", () => {
    const normalized = normalizeVersion({
      id: "v1",
      attributes: {
        platform: "IOS",
        versionString: "1.0.1",
        appVersionState: "READY_FOR_DISTRIBUTION",
        appStoreState: "READY_FOR_SALE",
        releaseType: "MANUAL",
      },
      relationships: { build: { data: { type: "builds", id: "b1" } } },
    });
    assert.equal(normalized.state, "READY_FOR_DISTRIBUTION");
    assert.equal(normalized.appStoreState, "READY_FOR_SALE");
    assert.equal(normalized.buildId, "b1");
  });
});

describe("parseWhatsNew", () => {
  it("reads the fenced notes for the requested marketing version", () => {
    const parsed = parseWhatsNew(NOTES, { marketingVersion: "1.0.2" });
    assert.equal(parsed.text, "Bug fixes");
    const ascii = parseWhatsNew("## What's new – 1.0.2\n```\nLine one\n```\n", { marketingVersion: "1.0.2" });
    assert.equal(ascii.text, "Line one");
  });

  it("does not borrow a fence from a later heading", () => {
    const markdown = [
      "## What's new – 1.0.2",
      "",
      "This section has no code fence.",
      "",
      "## What's new – 1.0.3",
      "",
      "```",
      "Later notes",
      "```",
      "",
      "## Other",
      "",
      "```",
      "Unrelated",
      "```",
    ].join("\n");
    const missing = parseWhatsNew(markdown, { marketingVersion: "1.0.2" });
    assert.equal(missing.text, null);
    assert.match(missing.reason, /no fenced code block/);
    assert.equal(parseWhatsNew(markdown, { marketingVersion: "1.0.3" }).text, "Later notes");
    const ownFence = [
      "## What's new – 1.0.2",
      "",
      "```",
      "Right notes",
      "```",
      "",
      "## Other",
      "",
      "```",
      "Wrong notes",
      "```",
    ].join("\n");
    assert.equal(parseWhatsNew(ownFence, { marketingVersion: "1.0.2" }).text, "Right notes");
  });

  it("does not publish the next section when a fence is left open", () => {
    const markdown = [
      "## What's new – 1.0.2",
      "",
      "```",
      "Bug fixes",
      "",
      "## What's new – 1.0.3",
      "",
      "```",
      "Later notes",
      "```",
    ].join("\n");
    const open = parseWhatsNew(markdown, { marketingVersion: "1.0.2" });
    assert.equal(open.text, null);
    assert.equal(open.matched, true);
    assert.match(open.reason, /not closed/);
    assert.equal(parseWhatsNew(markdown, { marketingVersion: "1.0.3" }).text, "Later notes");

    const beforeTopHeading = [
      "## What's new – 1.0.2",
      "",
      "```",
      "Bug fixes",
      "",
      "# Appendix",
      "",
      "```",
      "Unrelated",
      "```",
    ].join("\n");
    assert.equal(
      parseWhatsNew(beforeTopHeading, { marketingVersion: "1.0.2" }).text,
      "Bug fixes\n\n# Appendix"
    );

    const beforeInfoFence = [
      "## What's new – 1.0.2",
      "",
      "````",
      "# Highlights",
      "```",
      "inner fence",
      "~~~",
      "still notes",
      "````",
      "",
      "## Other",
      "",
      "```",
      "never closed",
    ].join("\n");
    assert.equal(
      parseWhatsNew(beforeInfoFence, { marketingVersion: "1.0.2" }).text,
      "# Highlights\n```\ninner fence\n~~~\nstill notes"
    );
  });

  it("keeps a markdown heading that is inside the fenced notes", () => {
    const markdown = [
      "## What's new – 1.0.2",
      "",
      "```",
      "# Highlights",
      "Bug fixes",
      "```",
      "",
      "## Other",
      "",
      "```",
      "Wrong notes",
      "```",
    ].join("\n");
    assert.equal(
      parseWhatsNew(markdown, { marketingVersion: "1.0.2" }).text,
      "# Highlights\nBug fixes"
    );
  });

  it("refuses notes written for a different version", () => {
    const parsed = parseWhatsNew(NOTES, { marketingVersion: "1.0.3" });
    assert.equal(parsed.text, null);
    assert.match(parsed.reason, /1\.0\.3/);
  });

  it("parses the repository metadata file for 1.0.1", () => {
    const markdown = fs.readFileSync(new URL("../../APP_STORE_METADATA.md", import.meta.url), "utf8");
    const parsed = parseWhatsNew(markdown, { marketingVersion: "1.0.1" });
    assert.match(parsed.text, /Delete your account from Settings/);
    const other = parseWhatsNew(markdown, { marketingVersion: "9.9.9" });
    assert.equal(other.text, null);
    assert.equal(parseWhatsNew(markdown, { marketingVersion: "1.0.1" }).text, parsed.text);
  });
});

describe("planSubmit", () => {
  const live = version();
  const draft = version({
    id: "ver-draft",
    versionString: "1.0.2",
    state: "PREPARE_FOR_SUBMISSION",
    appVersionState: "PREPARE_FOR_SUBMISSION",
    appStoreState: "PREPARE_FOR_SUBMISSION",
    releaseType: "MANUAL",
    buildId: null,
    createdDate: "2026-12-01T00:00:00Z",
  });

  it("plans a new AFTER_APPROVAL version, notes, build attachment, and review submission", () => {
    const result = planSubmit({
      builds: [build()],
      versions: [live],
      releaseType: "AFTER_APPROVAL",
      metadataMarkdown: NOTES,
      locale: "en-US",
    });
    assert.equal(result.ok, true);
    assert.equal(result.plan.action, "submit");
    assert.equal(result.plan.marketingVersion, "1.0.2");
    assert.equal(result.plan.version.action, "create");
    assert.equal(result.plan.whatsNew.source, "metadata");
    assert.equal(result.plan.whatsNew.text, "Bug fixes");
    const paths = result.plan.intendedMutations.map((mutation) => `${mutation.method} ${mutation.path}`);
    assert.deepEqual(paths, [
      "POST /v1/appStoreVersions",
      "PATCH /v1/appStoreVersionLocalizations",
      "PATCH /v1/appStoreVersions/{new-version-id}/relationships/build",
      "POST /v1/reviewSubmissions",
      "POST /v1/reviewSubmissionItems",
      "PATCH /v1/reviewSubmissions/{new-submission-id}",
    ]);
    assert.equal(paths.some((path) => path.includes("appStoreVersionReleaseRequests")), false);
  });

  it("does not keep existing notes when the matching section cannot be read", () => {
    const broken = planSubmit({
      builds: [build()],
      versions: [live, draft],
      existingWhatsNew: "Old notes",
      metadataMarkdown: "## What's new – 1.0.2\n\nNo fence here.\n",
    });
    assert.equal(broken.ok, false);
    assert.match(broken.errors[0], /no fenced code block/);

    const otherVersion = planSubmit({
      builds: [build()],
      versions: [live, draft],
      existingWhatsNew: "Old notes",
      metadataMarkdown: NOTES.replace("1.0.2", "1.0.1"),
    });
    assert.equal(otherVersion.ok, true);
    assert.equal(otherVersion.plan.whatsNew.source, "existing");
    assert.equal(otherVersion.plan.whatsNew.text, "Old notes");
  });

  it("fails a dry-run validation when an update has no What's New", () => {
    const result = planSubmit({
      builds: [build()],
      versions: [live],
      metadataMarkdown: "# nothing here\n",
    });
    assert.equal(result.ok, false);
    assert.equal(result.plan, null);
    assert.match(result.errors[0], /What's New/);
  });

  it("does not require What's New for the first version", () => {
    const result = planSubmit({
      builds: [build({ marketingVersion: "1.0.0" })],
      versions: [],
      whatsNewText: "ignored on first release",
    });
    assert.equal(result.ok, true);
    assert.equal(result.plan.whatsNew.source, "none");
    assert.equal(result.plan.intendedMutations.some((mutation) => mutation.path.includes("Localizations")), false);
    assert.match(result.warnings.join(" "), /First App Store version/);
  });

  it("treats a truncated version history as an update", () => {
    assert.equal(isFirstAppStoreRelease([], { truncated: true }), false);
    const result = planSubmit({
      builds: [build()],
      versions: [],
      versionsTruncated: true,
    });
    assert.equal(result.ok, false);
    assert.match(result.errors[0], /What's New/);
  });

  it("reuses an editable version, keeps existing notes, and sets MANUAL", () => {
    const result = planSubmit({
      builds: [build({ usesNonExemptEncryption: null })],
      versions: [live, { ...draft, releaseType: "AFTER_APPROVAL" }],
      releaseType: "MANUAL",
      existingWhatsNew: "Already written",
      openReviewSubmissions: [{
        id: "sub-empty",
        state: "READY_FOR_REVIEW",
        platform: "IOS",
        appStoreVersionIds: [],
        otherItemCount: 0,
      }],
    });
    assert.equal(result.ok, true);
    assert.equal(result.plan.version.action, "reuse");
    assert.equal(result.plan.whatsNew.source, "existing");
    assert.equal(result.plan.reviewSubmission.action, "reuse");
    const paths = result.plan.intendedMutations.map((mutation) => mutation.path);
    assert.ok(paths.includes("/v1/appStoreVersions/ver-draft"));
    assert.ok(paths.includes("/v1/builds/build-1"));
    assert.equal(paths.includes("/v1/appStoreVersionLocalizations"), false);
    assert.equal(paths.includes("/v1/reviewSubmissions"), false);
    assert.ok(paths.some((path) => path.includes("/relationships/build")));
  });

  it("refuses to create a version while another editable version is open", () => {
    const result = planSubmit({
      builds: [build({ marketingVersion: "1.0.3" })],
      versions: [live, draft],
      marketingVersion: "1.0.3",
      whatsNewText: "Notes",
    });
    assert.equal(result.ok, false);
    assert.match(result.errors[0], /1\.0\.2 \(PREPARE_FOR_SUBMISSION\)/);
  });

  it("points PENDING_DEVELOPER_RELEASE at the release action", () => {
    const result = planSubmit({
      builds: [build()],
      versions: [version({
        versionString: "1.0.2",
        state: "PENDING_DEVELOPER_RELEASE",
        appVersionState: "PENDING_DEVELOPER_RELEASE",
        appStoreState: "PENDING_DEVELOPER_RELEASE",
      })],
    });
    assert.equal(result.ok, false);
    assert.match(result.errors[0], /release action/);
  });

  it("reports an already-submitted version with the same build as a no-op", () => {
    const result = planSubmit({
      builds: [build()],
      versions: [live, version({
        id: "ver-review",
        versionString: "1.0.2",
        state: "WAITING_FOR_REVIEW",
        appVersionState: "WAITING_FOR_REVIEW",
        appStoreState: "WAITING_FOR_REVIEW",
        buildId: "build-1",
      })],
    });
    assert.equal(result.ok, true);
    assert.equal(result.plan.action, "already-submitted");
    assert.deepEqual(result.plan.intendedMutations, []);
  });

  it("will not submit a draft review that contains other items", () => {
    const result = planSubmit({
      builds: [build()],
      versions: [live, draft],
      existingWhatsNew: "Notes",
      openReviewSubmissions: [{
        id: "sub-busy",
        state: "READY_FOR_REVIEW",
        platform: "IOS",
        appStoreVersionIds: ["someone-else"],
        otherItemCount: 0,
      }],
    });
    assert.equal(result.ok, false);
    assert.match(result.errors[0], /other items/);
  });

  it("only submits a READY_FOR_REVIEW version when the attached build matches", () => {
    const ready = version({
      id: "ver-ready",
      versionString: "1.0.2",
      state: "READY_FOR_REVIEW",
      appVersionState: "READY_FOR_REVIEW",
      appStoreState: "READY_FOR_REVIEW",
      buildId: "build-1",
    });
    const result = planSubmit({
      builds: [build()],
      versions: [live, ready],
      existingWhatsNew: "Already there",
      whatsNewText: "do not apply",
    });
    assert.equal(result.ok, true);
    assert.equal(result.plan.version.action, "submit-only");
    assert.equal(result.plan.whatsNew.source, "existing");
    const paths = result.plan.intendedMutations.map((mutation) => mutation.path);
    assert.equal(paths.some((path) => path.includes("Localizations") || path.includes("relationships/build")), false);
    assert.ok(paths.includes("/v1/reviewSubmissions"));

    const mismatch = planSubmit({
      builds: [build()],
      versions: [live, { ...ready, buildId: "other-build" }],
      existingWhatsNew: "Already there",
    });
    assert.equal(mismatch.ok, false);
    assert.match(mismatch.errors[0], /READY_FOR_REVIEW/);
  });

  it("prefers an explicit whats_new input over the metadata file", () => {
    const result = planSubmit({
      builds: [build()],
      versions: [live],
      whatsNewText: "From input",
      metadataMarkdown: NOTES,
    });
    assert.equal(result.ok, true);
    assert.deepEqual(result.plan.whatsNew, {
      source: "input",
      text: "From input",
      headingVersion: null,
    });
  });
});

describe("planRelease", () => {
  it("releases the only version pending developer release", () => {
    const result = planRelease({
      versions: [
        version(),
        version({
          id: "pending",
          versionString: "1.0.2",
          state: "PENDING_DEVELOPER_RELEASE",
          appVersionState: "PENDING_DEVELOPER_RELEASE",
          appStoreState: "PENDING_DEVELOPER_RELEASE",
        }),
      ],
    });
    assert.equal(result.ok, true);
    assert.equal(result.plan.version.id, "pending");
    assert.equal(result.plan.intendedMutations[0].path, "/v1/appStoreVersionReleaseRequests");
  });

  it("asks for a version when more than one is pending", () => {
    const result = planRelease({
      versions: [
        version({ id: "a", versionString: "1.0.2", state: "PENDING_DEVELOPER_RELEASE", appVersionState: "PENDING_DEVELOPER_RELEASE" }),
        version({ id: "b", versionString: "1.0.3", state: "PENDING_DEVELOPER_RELEASE", appVersionState: "PENDING_DEVELOPER_RELEASE" }),
      ],
    });
    assert.equal(result.ok, false);
    assert.match(result.errors[0], /Pass the version input/);
  });

  it("does not post when the named version is already releasing or live", () => {
    const result = planRelease({
      versions: [version({ versionString: "1.0.2", state: "READY_FOR_SALE", appVersionState: "", appStoreState: "READY_FOR_SALE" })],
      marketingVersion: "1.0.2",
    });
    assert.equal(result.ok, true);
    assert.equal(result.plan.action, "noop");
    assert.deepEqual(result.plan.intendedMutations, []);
  });

  it("rejects a version that is still editable", () => {
    const result = planRelease({
      versions: [version({
        versionString: "1.0.2",
        state: "PREPARE_FOR_SUBMISSION",
        appVersionState: "PREPARE_FOR_SUBMISSION",
        appStoreState: "PREPARE_FOR_SUBMISSION",
      })],
      marketingVersion: "1.0.2",
    });
    assert.equal(result.ok, false);
    assert.match(result.errors[0], /PREPARE_FOR_SUBMISSION/);
  });
});

describe("readOptions", () => {
  it("rejects a real submit when dry-run was left unset", () => {
    assert.throws(
      () => readOptions({ ASC_ACTION: "submit" }, { cwd: "/repo" }),
      /ASC_DRY_RUN is unset/
    );
    const dry = readOptions({ ASC_ACTION: "submit", ASC_DRY_RUN: "true", ASC_WHATS_NEW: "Line\\nTwo" }, { cwd: "/repo" });
    assert.equal(dry.dryRun, true);
    assert.equal(dry.whatsNew, "Line\nTwo");
    assert.equal(dry.releaseType, "AFTER_APPROVAL");
    assert.equal(dry.metadataPath, "/repo/APP_STORE_METADATA.md");
    const real = readOptions({ ASC_ACTION: "release", ASC_DRY_RUN: "0", ASC_VERSION: " 1.0.2 " }, { cwd: "/repo" });
    assert.equal(real.dryRun, false);
    assert.equal(real.version, "1.0.2");
    assert.throws(
      () => readOptions({ ASC_ACTION: "submit", ASC_DRY_RUN: "flase" }, { cwd: "/repo" }),
      /ASC_DRY_RUN must be 1 or 0/
    );
  });

  it("lets check run without a dry-run flag", () => {
    const options = readOptions({ ASC_ACTION: "check" }, { cwd: "/repo" });
    assert.equal(options.action, "check");
    assert.equal(options.dryRun, false);
    assert.equal(options.syncMetadata, false);
  });

  it("defaults submit to metadata sync and accepts sync-metadata", () => {
    const submit = readOptions({ ASC_ACTION: "submit", ASC_DRY_RUN: "1" }, { cwd: "/repo" });
    assert.equal(submit.syncMetadata, true);
    const skipped = readOptions({
      ASC_ACTION: "submit",
      ASC_DRY_RUN: "1",
      ASC_SYNC_METADATA: "0",
    }, { cwd: "/repo" });
    assert.equal(skipped.syncMetadata, false);
    assert.throws(
      () => readOptions({ ASC_ACTION: "sync-metadata" }, { cwd: "/repo" }),
      /ASC_DRY_RUN is unset/
    );
    const sync = readOptions({ ASC_ACTION: "sync-metadata", ASC_DRY_RUN: "1" }, { cwd: "/repo" });
    assert.equal(sync.action, "sync");
    assert.equal(sync.syncMetadata, true);
  });

  it("accepts locale all and metadata-only validation", () => {
    const all = readOptions({
      ASC_ACTION: "sync-metadata",
      ASC_DRY_RUN: "1",
      ASC_LOCALE: "all",
    }, { cwd: "/repo" });
    assert.equal(all.locale, "all");
    const metadataOnly = readOptions({
      ASC_METADATA_ONLY: "1",
      ASC_LOCALE: "es-MX",
    }, { cwd: "/repo" });
    assert.equal(metadataOnly.action, "sync");
    assert.equal(metadataOnly.metadataOnly, true);
    assert.equal(metadataOnly.dryRun, true);
    assert.equal(metadataOnly.locale, "es-MX");
    assert.throws(
      () => readOptions({ ASC_ACTION: "sync", ASC_DRY_RUN: "1", ASC_LOCALE: "all,en-US" }, { cwd: "/repo" }),
      /cannot be combined/
    );
  });
});

describe("buildCheckReport", () => {
  it("prints version, build number, processing state, upload date, and store state", () => {
    const normalized = normalizeBuild({
      id: "b1",
      attributes: {
        version: "42",
        uploadedDate: "2026-12-18T12:00:00Z",
        processingState: "VALID",
        expired: false,
      },
      relationships: { preReleaseVersion: { data: { type: "preReleaseVersions", id: "pre-1" } } },
    }, new Map([
      ["preReleaseVersions:pre-1", { type: "preReleaseVersions", id: "pre-1", attributes: { version: "1.0.2", platform: "IOS" } }],
    ]));
    const report = buildCheckReport({
      app: { id: "app-1", name: "Workout Log AI", bundleId: "com.acianfrocco.FitLog" },
      builds: [normalized],
      versions: [version()],
    });
    const text = formatCheckReport(report);
    assert.match(text, /version=1\.0\.2 buildNumber=42 processingState=VALID uploadedDate=2026-12-18T12:00:00Z/);
    assert.match(text, /version=1\.0\.1 state=READY_FOR_DISTRIBUTION \(appStoreState READY_FOR_SALE\)/);
    assert.equal(report.versions[0].state, "READY_FOR_DISTRIBUTION");
    assert.equal(report.versions[0].appStoreState, "READY_FOR_SALE");
  });
});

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

/** Minimal valid PNG with a chosen IHDR size. Pixel data is a single filtered scanline. */
function makePng(width, height) {
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8;
  ihdr[9] = 2;
  const raw = Buffer.alloc(1 + width * 3);
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    pngChunk("IHDR", ihdr),
    pngChunk("IDAT", raw),
    pngChunk("IEND", Buffer.alloc(0)),
  ]);
}

function withTempDir(fn) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "asc-shots-"));
  try {
    return fn(dir);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

describe("parseAppStoreMetadata", () => {
  const markdown = fs.readFileSync(new URL("../../APP_STORE_METADATA.md", import.meta.url), "utf8");

  it("parses every Carbide listing field from the repository metadata file", () => {
    const parsed = parseAppStoreMetadata(markdown, { marketingVersion: "1.3" });
    assert.equal(parsed.ok, true, parsed.errors.join("; "));
    assert.equal(parsed.fields.name, "Carbide: AI Workout & Gym Log");
    assert.equal(characterCount(parsed.fields.name), 29);
    assert.equal(parsed.fields.subtitle, "Strength training tracker");
    assert.equal(characterCount(parsed.fields.subtitle), 25);
    assert.equal(
      parsed.fields.keywords,
      "lifting,progressive,overload,hypertrophy,periodization,reps,sets,weights,journal,planner,logger"
    );
    assert.equal(characterCount(parsed.fields.keywords), 95);
    assert.equal(
      parsed.fields.promotionalText,
      "New: Carbide on Apple Watch. Log sets from your wrist with the Digital Crown and get haptic rest countdowns. Calm, fast strength logging."
    );
    assert.ok(characterCount(parsed.fields.promotionalText) <= 170);
    assert.match(parsed.fields.description, /Carbide is the iPhone workout log/);
    assert.match(parsed.fields.description, /full workout history/);
    assert.match(parsed.fields.description, /Free CSV workout export/);
    assert.doesNotMatch(parsed.fields.description, /14-day history/);
    assert.ok(characterCount(parsed.fields.description) <= 4000);
    assert.equal(parsed.fields.supportUrl, "https://cianfrocco4.github.io/FitLog/support.html");
    assert.equal(parsed.fields.marketingUrl, "https://cianfrocco4.github.io/FitLog/");
    assert.equal(parsed.fields.privacyPolicyUrl, "https://cianfrocco4.github.io/FitLog/privacy-policy.html");
    assert.match(parsed.fields.whatsNew, /Carbide 1\.3/);
    assert.equal(parsed.fields.headingVersion, "1.3");
    const notes11 = parseWhatsNew(markdown, { marketingVersion: "1.1" });
    assert.match(notes11.text, /Carbide 1\.1/);
    const notes101 = parseWhatsNew(markdown, { marketingVersion: "1.0.1" });
    assert.match(notes101.text, /Delete your account from Settings/);
  });

  it("rejects fields that exceed Apple's character limits", () => {
    const errors = validateMetadataLimits({
      name: "N".repeat(31),
      subtitle: "S".repeat(31),
      keywords: "k".repeat(101),
      promotionalText: "p".repeat(171),
      description: "d".repeat(4001),
      whatsNew: "w".repeat(4001),
    });
    assert.equal(errors.length, 6);
    assert.match(errors.join("\n"), /name is 31 characters \(Apple's limit is 30\)/);
    assert.match(errors.join("\n"), /subtitle is 31 characters/);
    assert.match(errors.join("\n"), /keywords is 101 characters \(Apple's limit is 100\)/);
    assert.match(errors.join("\n"), /promotionalText is 171 characters \(Apple's limit is 170\)/);
    assert.match(errors.join("\n"), /description is 4001 characters \(Apple's limit is 4000\)/);
    assert.match(errors.join("\n"), /whatsNew is 4001 characters \(Apple's limit is 4000\)/);

    const tooLong = markdown.replace(
      "```\nCarbide: AI Workout & Gym Log\n```",
      "```\nCarbide: AI Workout & Gym Log!!!!\n```"
    );
    const parsed = parseAppStoreMetadata(tooLong, { marketingVersion: "1.3" });
    assert.equal(parsed.ok, false);
    assert.match(parsed.errors.join(" "), /name is 33 characters/);
  });

  it("keeps default parsing on the top-level en-US sections", () => {
    const implicit = parseAppStoreMetadata(markdown, { marketingVersion: "1.4" });
    const explicit = parseAppStoreMetadata(markdown, { marketingVersion: "1.4", locale: "en-US" });
    assert.equal(implicit.ok, true, implicit.errors.join("; "));
    assert.deepEqual(explicit.fields, implicit.fields);
    assert.equal(implicit.fields.name, "Carbide: AI Workout & Gym Log");
    assert.equal(implicit.fields.subtitle, "Strength training tracker");
    assert.match(implicit.fields.description, /natural-language program builder/);
    assert.doesNotMatch(implicit.fields.description, /programme builder/);
    assert.match(implicit.fields.whatsNew, /New ways to train around limitations/);
    assert.equal(parseWhatsNew(markdown, { marketingVersion: "1.4" }).text, implicit.fields.whatsNew);
  });
});

describe("localized App Store metadata", () => {
  const markdown = fs.readFileSync(new URL("../../APP_STORE_METADATA.md", import.meta.url), "utf8");
  const expected = {
    "es-MX": {
      name: "Carbide: Diario de Pesas",
      subtitle: "Registro y rutinas de gym",
      keywords: "entrenamiento,fuerza,musculacion,ejercicio,bodybuilding,powerlifting,routine,barbell,dumbbell",
      promotionalText: "Nuevo: Carbide en Apple Watch. Registra series desde tu muñeca con la Digital Crown y recibe avisos de vibración en tu descanso. Un diario de fuerza tranquilo y rápido.",
      descriptionStart: "Carbide es el registro de entrenamientos",
      whatsNewStart: "Nuevas formas de entrenar con limitaciones",
    },
    "en-GB": {
      name: "Carbide: AI Workout & Gym Log",
      subtitle: "Strength training tracker",
      keywords: "lifting,progressive,overload,hypertrophy,periodisation,reps,sets,weights,journal,planner,programme",
      promotionalText: "New: Carbide on Apple Watch. Log sets from your wrist with the Digital Crown and get haptic rest countdowns. Calm, fast strength logging.",
      descriptionStart: "Carbide is the iPhone workout log",
      whatsNewStart: "New ways to train around limitations",
    },
    "en-CA": {
      name: "Carbide: AI Workout & Gym Log",
      subtitle: "Strength training tracker",
      keywords: "lifting,progressive,overload,hypertrophy,periodization,reps,sets,weights,journal,planner,logger",
      promotionalText: "New: Carbide on Apple Watch. Log sets from your wrist with the Digital Crown and get haptic rest countdowns. Calm, fast strength logging.",
      descriptionStart: "Carbide is the iPhone workout log",
      whatsNewStart: "New ways to train around limitations",
    },
    "en-AU": {
      name: "Carbide: AI Workout & Gym Log",
      subtitle: "Strength training tracker",
      keywords: "lifting,progressive,overload,hypertrophy,periodization,reps,sets,weights,journal,planner,logger",
      promotionalText: "New: Carbide on Apple Watch. Log sets from your wrist with the Digital Crown and get haptic rest countdowns. Calm, fast strength logging.",
      descriptionStart: "Carbide is the iPhone workout log",
      whatsNewStart: "New ways to train around limitations",
    },
  };

  it("enumerates en-US plus every configured localization", () => {
    assert.deepEqual(listConfiguredLocales(markdown), ["en-US", "es-MX", "en-GB", "en-CA", "en-AU"]);
    assert.deepEqual(resolveMetadataLocales(markdown, "all"), ["en-US", "es-MX", "en-GB", "en-CA", "en-AU"]);
    assert.deepEqual(resolveMetadataLocales(markdown, "en-GB"), ["en-GB"]);
    assert.deepEqual(resolveMetadataLocales(markdown, "es-MX,en-AU"), ["es-MX", "en-AU"]);
  });

  for (const [locale, fields] of Object.entries(expected)) {
    it(`parses ${locale} listing copy from APP_STORE_METADATA.md`, () => {
      const parsed = parseAppStoreMetadata(markdown, { marketingVersion: "1.4", locale });
      assert.equal(parsed.ok, true, parsed.errors.join("; "));
      assert.equal(parsed.fields.name, fields.name);
      assert.equal(parsed.fields.subtitle, fields.subtitle);
      assert.equal(parsed.fields.keywords, fields.keywords);
      assert.equal(parsed.fields.promotionalText, fields.promotionalText);
      assert.match(parsed.fields.description, new RegExp(fields.descriptionStart));
      assert.match(parsed.fields.whatsNew, new RegExp(fields.whatsNewStart));
      assert.equal(parsed.fields.headingVersion, "1.4");
      assert.ok(characterCount(parsed.fields.name) <= 30);
      assert.ok(characterCount(parsed.fields.subtitle) <= 30);
      assert.ok(characterCount(parsed.fields.keywords) <= 100);
      assert.ok(characterCount(parsed.fields.promotionalText) <= 170);
      assert.ok(characterCount(parsed.fields.description) <= 4000);
      assert.ok(characterCount(parsed.fields.whatsNew) <= 4000);
      assert.equal(parsed.fields.supportUrl, "https://cianfrocco4.github.io/FitLog/support.html");
      if (locale === "en-GB" || locale === "en-AU") {
        assert.match(parsed.fields.description, /natural-language programme builder/);
      }
      if (locale === "es-MX") {
        assert.equal(characterCount(parsed.fields.name), 24);
        assert.equal(characterCount(parsed.fields.subtitle), 25);
        assert.equal(characterCount(parsed.fields.keywords), 93);
        assert.equal(characterCount(parsed.fields.promotionalText), 168);
        assert.doesNotMatch(parsed.fields.description, /Carbide is the iPhone workout log/);
      }
      if (locale === "en-GB") {
        assert.equal(characterCount(parsed.fields.subtitle), 25);
        assert.equal(characterCount(parsed.fields.keywords), 98);
      }
      if (locale === "en-AU") {
        assert.equal(characterCount(parsed.fields.subtitle), 25);
        assert.equal(characterCount(parsed.fields.keywords), 95);
      }
    });
  }

  it("validates every configured locale in all mode", () => {
    const validated = validateMetadataLocales(markdown, { locale: "all", marketingVersion: "1.4" });
    assert.equal(validated.ok, true, validated.errors.join("; "));
    assert.deepEqual(validated.locales, ["en-US", "es-MX", "en-GB", "en-CA", "en-AU"]);
    assert.equal(validated.results.length, 5);
  });

  it("parses 1.7 What’s New for all five locales with Apple Watch first", () => {
    const expectedNotes = {
      "en-US": "Carbide 1.7\n\n• New Apple Watch app: see your current set, adjust weight and reps with the Digital Crown, log sets that sync to your iPhone, and use a rest countdown with haptics\n• Fixed the \"At a glance\" count in History, which could incorrectly show \"3 of 0 planned sessions\"\n• Fixed a layout issue on the Coach tab where a line could sit behind the title",
      "es-MX": "Carbide 1.7\n\n• Nueva app para Apple Watch: consulta tu serie actual, ajusta el peso y las repeticiones con la Digital Crown, registra series que se sincronizan con tu iPhone y usa una cuenta regresiva de descanso con avisos de vibración\n• Corregimos el conteo de la sección \"At a glance\" en Historial, que a veces mostraba por error 3 de 0 sesiones planeadas\n• Corregimos un problema de diseño en la pestaña Coach, donde una línea podía quedar detrás del título",
      "en-GB": "Carbide 1.7\n\n• New Apple Watch app: see your current set, adjust weight and reps with the Digital Crown, log sets that sync to your iPhone, and use a rest countdown with haptics\n• Fixed the \"At a glance\" count in History, which could incorrectly show \"3 of 0 planned sessions\"\n• Fixed a layout issue on the Coach tab where a line could sit behind the title",
      "en-CA": "Carbide 1.7\n\n• New Apple Watch app: see your current set, adjust weight and reps with the Digital Crown, log sets that sync to your iPhone, and use a rest countdown with haptics\n• Fixed the \"At a glance\" count in History, which could incorrectly show \"3 of 0 planned sessions\"\n• Fixed a layout issue on the Coach tab where a line could sit behind the title",
      "en-AU": "Carbide 1.7\n\n• New Apple Watch app: see your current set, adjust weight and reps with the Digital Crown, log sets that sync to your iPhone, and use a rest countdown with haptics\n• Fixed the \"At a glance\" count in History, which could incorrectly show \"3 of 0 planned sessions\"\n• Fixed a layout issue on the Coach tab where a line could sit behind the title"
    };
    const expectedDescriptionAdditions = {
      "en-US": "With the Apple Watch app, you can see your current set, adjust weight and reps with the Digital Crown, log sets that sync to your iPhone, and follow a rest countdown with haptics.",
      "es-MX": "Con la app de Apple Watch, puedes consultar tu serie actual, ajustar el peso y las repeticiones con la Digital Crown, registrar series que se sincronizan con tu iPhone y usar una cuenta regresiva de descanso con avisos de vibración.",
      "en-GB": "With the Apple Watch app, you can see your current set, adjust weight and reps with the Digital Crown, log sets that sync to your iPhone, and follow a rest countdown with haptics.",
      "en-CA": "With the Apple Watch app, you can see your current set, adjust weight and reps with the Digital Crown, log sets that sync to your iPhone, and follow a rest countdown with haptics.",
      "en-AU": "With the Apple Watch app, you can see your current set, adjust weight and reps with the Digital Crown, log sets that sync to your iPhone, and follow a rest countdown with haptics."
    };
    assert.deepEqual(Object.keys(expectedNotes), listConfiguredLocales(markdown));
    for (const locale of Object.keys(expectedNotes)) {
      const notes = parseWhatsNew(markdown, { marketingVersion: "1.7", locale });
      assert.equal(notes.headingVersion, "1.7", locale);
      assert.equal(notes.text, expectedNotes[locale], locale);
      const bullets = notes.text.split("\n").filter((line) => line.startsWith("• "));
      assert.equal(bullets.length, 3, locale);
      assert.match(bullets[0], locale === "es-MX" ? /^• Nueva app para Apple Watch:/ : /^• New Apple Watch app:/, locale);
      assert.ok(characterCount(notes.text) <= 4000, locale);

      const parsed = parseAppStoreMetadata(markdown, { marketingVersion: "1.7", locale });
      assert.equal(parsed.ok, true, parsed.errors.join("; "));
      assert.equal(parsed.fields.whatsNew, expectedNotes[locale], locale);
      assert.equal(parsed.fields.headingVersion, "1.7", locale);
      assert.ok(parsed.fields.description.includes(expectedDescriptionAdditions[locale]), locale);
      assert.ok(characterCount(parsed.fields.promotionalText) <= 170, locale);
      assert.ok(characterCount(parsed.fields.description) <= 4000, locale);

      const previous = parseWhatsNew(markdown, { marketingVersion: "1.6", locale });
      assert.equal(previous.headingVersion, "1.6", locale);
      assert.match(previous.text, /^Carbide 1\.6\n/, locale);
    }
  });

  it("throws for an unknown locale instead of falling back to en-US", () => {
    assert.throws(
      () => parseAppStoreMetadata(markdown, { marketingVersion: "1.4", locale: "fr-FR" }),
      /fr-FR.*Refusing to fall back to en-US/
    );
    assert.throws(
      () => parseWhatsNew(markdown, { marketingVersion: "1.4", locale: "fr-FR" }),
      /fr-FR.*Refusing to fall back to en-US/
    );
    assert.throws(
      () => resolveMetadataLocales(markdown, "fr-FR"),
      /fr-FR.*Refusing to fall back to en-US/
    );
    assert.throws(
      () => validateMetadataLocales(markdown, { locale: "fr-FR", marketingVersion: "1.4" }),
      /fr-FR.*Refusing to fall back to en-US/
    );
  });

  it("applies a custom What's New only to the primary locale and skips it on first release", () => {
    assert.equal(
      resolveLocaleWhatsNew({
        parsedWhatsNew: "English notes",
        overrideText: "Custom notes",
        locale: "en-US",
        primaryLocale: "en-US",
        includeWhatsNew: true,
      }),
      "Custom notes"
    );
    assert.equal(
      resolveLocaleWhatsNew({
        parsedWhatsNew: "Notas en español",
        overrideText: "Custom notes",
        locale: "es-MX",
        primaryLocale: "en-US",
        includeWhatsNew: true,
      }),
      "Notas en español"
    );
    assert.equal(
      resolveLocaleWhatsNew({
        parsedWhatsNew: "English notes",
        overrideText: "Custom notes",
        locale: "en-US",
        primaryLocale: "en-US",
        includeWhatsNew: false,
      }),
      null
    );
  });

  it("throws when a configured locale is missing required fields", () => {
    const incomplete = `${markdown}\n\n## Localizations\n\n### Name (fr-CA)\n\n\`\`\`\nCarbide\n\`\`\`\n`;
    assert.throws(
      () => parseAppStoreMetadata(incomplete, { marketingVersion: "1.4", locale: "fr-CA" }),
      /fr-CA is incomplete|missing the Subtitle \(fr-CA\)/
    );
  });
});

describe("planMetadataSync", () => {
  const desired = {
    name: "Carbide: AI Workout & Gym Log",
    subtitle: "Strength, HRV & readiness",
    privacyPolicyUrl: "https://cianfrocco4.github.io/FitLog/privacy-policy.html",
    description: "New description",
    keywords: "tracker,hypertrophy",
    promotionalText: "Promo",
    supportUrl: "https://cianfrocco4.github.io/FitLog/support.html",
    marketingUrl: "https://cianfrocco4.github.io/FitLog/",
    whatsNew: "Carbide 1.1",
  };

  it("plans creates when localizations are missing", () => {
    const planned = planMetadataSync({ desired, locale: "en-US" });
    assert.equal(planned.ok, true);
    assert.equal(planned.plan.appInfo.action, "create");
    assert.equal(planned.plan.versionLocalization.action, "create");
    const text = formatMetadataPlan(planned.plan);
    assert.match(text, /POST \/v1\/appInfoLocalizations/);
    assert.match(text, /POST \/v1\/appStoreVersionLocalizations/);
    assert.match(text, /name: null -> "Carbide: AI Workout & Gym Log"/);
  });

  it("plans patches only for changed fields and stays quiet when unchanged", () => {
    const planned = planMetadataSync({
      desired,
      locale: "en-US",
      currentAppInfo: {
        name: "Workout Log AI",
        subtitle: "Strength, HRV & readiness",
        privacyPolicyUrl: desired.privacyPolicyUrl,
      },
      currentVersion: {
        description: "Old description",
        keywords: desired.keywords,
        promotionalText: desired.promotionalText,
        supportUrl: desired.supportUrl,
        marketingUrl: desired.marketingUrl,
        whatsNew: "Old notes",
      },
    });
    assert.equal(planned.plan.appInfo.action, "update");
    assert.deepEqual(planned.plan.appInfo.changes.map((change) => change.field), ["name"]);
    assert.deepEqual(
      planned.plan.versionLocalization.changes.map((change) => change.field),
      ["description", "whatsNew"]
    );
    const unchanged = planMetadataSync({
      desired,
      currentAppInfo: {
        name: desired.name,
        subtitle: desired.subtitle,
        privacyPolicyUrl: desired.privacyPolicyUrl,
      },
      currentVersion: {
        description: desired.description,
        keywords: desired.keywords,
        promotionalText: desired.promotionalText,
        supportUrl: desired.supportUrl,
        marketingUrl: desired.marketingUrl,
        whatsNew: desired.whatsNew,
      },
    });
    assert.equal(unchanged.plan.appInfo.action, "unchanged");
    assert.equal(unchanged.plan.versionLocalization.action, "unchanged");
    assert.deepEqual(unchanged.plan.intendedMutations, []);
  });

  it("picks the editable appInfo and ignores the live listing", () => {
    const selected = selectEditableAppInfo([
      { id: "live", attributes: { appStoreState: "READY_FOR_SALE" } },
      { id: "draft", attributes: { appStoreState: "PREPARE_FOR_SUBMISSION" } },
    ]);
    assert.equal(selected.ok, true);
    assert.equal(selected.appInfo.id, "draft");
  });
});

describe("screenshot planning", () => {
  it("discovers PNGs in alphabetical order, including a nested artifact folder", () => {
    withTempDir((dir) => {
      const nested = path.join(dir, "carbide-screenshots");
      fs.mkdirSync(nested);
      fs.writeFileSync(path.join(nested, "02-active-workout.png"), makePng(1320, 2868));
      fs.writeFileSync(path.join(nested, "01-readiness.png"), makePng(1320, 2868));
      fs.writeFileSync(path.join(nested, "notes.txt"), "ignore");
      const found = discoverScreenshots(dir);
      assert.equal(found.ok, true);
      assert.deepEqual(found.files.map((file) => path.basename(file)), [
        "01-readiness.png",
        "02-active-workout.png",
      ]);
    });
  });

  it("reads PNG IHDR dimensions and maps App Store display types", () => {
    const png = makePng(1290, 2796);
    assert.deepEqual(readPngDimensions(png), { width: 1290, height: 2796 });
    assert.equal(resolveScreenshotDisplayType(1320, 2868), "APP_IPHONE_67");
    assert.equal(resolveScreenshotDisplayType(1290, 2796), "APP_IPHONE_67");
    assert.equal(resolveScreenshotDisplayType(1284, 2778), "APP_IPHONE_65");
    assert.equal(resolveScreenshotDisplayType(100, 100, "APP_IPHONE_67"), "APP_IPHONE_67");
    assert.throws(() => resolveScreenshotDisplayType(100, 100), /Cannot auto-detect/);
    assert.throws(() => resolveScreenshotDisplayType(422, 514), /Cannot auto-detect/);
    assert.throws(() => readPngDimensions(Buffer.from("not a png")), /not a PNG/);
  });

  it("rejects a watch-only screenshot source before any iPhone plan is built", () => {
    withTempDir((dir) => {
      const watchDir = path.join(dir, "watch");
      fs.mkdirSync(watchDir);
      fs.writeFileSync(path.join(watchDir, "01-watch.png"), makePng(422, 514));
      const discovered = discoverScreenshots(dir);
      assert.equal(discovered.ok, true);
      assert.equal(path.basename(discovered.directory), "watch");
      const planned = planScreenshotSync({ directory: dir, displayType: "AUTO" });
      assert.equal(planned.ok, false);
      assert.match(planned.errors.join(" "), /Cannot auto-detect screenshot display type for 422x514/);
    });
  });

  it("builds a dry-run screenshot plan with checksums and no mutations executed", () => {
    withTempDir((dir) => {
      const first = makePng(1320, 2868);
      const second = makePng(1320, 2868);
      fs.writeFileSync(path.join(dir, "02-history.png"), second);
      fs.writeFileSync(path.join(dir, "01-readiness.png"), first);
      const planned = planScreenshotSync({ directory: dir, displayType: "AUTO" });
      assert.equal(planned.ok, true, planned.errors.join("; "));
      assert.equal(planned.plan.displayType, "APP_IPHONE_67");
      assert.deepEqual(planned.plan.screenshots.map((shot) => shot.fileName), [
        "01-readiness.png",
        "02-history.png",
      ]);
      assert.equal(planned.plan.screenshots[0].checksum, md5Hex(first));
      assert.equal(planned.plan.screenshots[0].width, 1320);
      assert.equal(planned.plan.screenshots[0].height, 2868);
      const text = formatScreenshotPlan(planned.plan);
      assert.match(text, /01-readiness\.png 1320x2868/);
      assert.match(text, /APP_IPHONE_67/);
      assert.match(text, /POST \/v1\/appScreenshots/);
      assert.match(text, /PATCH \/v1\/appScreenshots\/\{id\}/);
    });
  });

  it("plans the committed 00-log-every-set.png first in the 7-image v1.6 set", () => {
    const repoRoot = path.resolve(path.dirname(new URL(import.meta.url).pathname), "../..");
    const committed = path.join(repoRoot, "store-assets/screenshots");
    // The approved PNG is committed as base64 text and decoded by asc-release.yml.
    const encoded = fs.readFileSync(path.join(committed, "00-log-every-set.png.b64"), "utf8");
    const approved = Buffer.from(encoded, "base64");
    assert.equal(approved.subarray(0, 8).toString("hex"), "89504e470d0a1a0a");
    assert.deepEqual(readPngDimensions(approved), { width: 1320, height: 2868 });
    assert.equal(md5Hex(approved), "41dd69c3ab95200e87058baa4dd2a197");
    assert.deepEqual(
      fs.readdirSync(committed).filter((name) => name.toLowerCase().endsWith(".png")).sort(),
      [],
      "no file with a .png name is committed; the image ships as .png.b64"
    );
    const captures = [
      "01-readiness.png",
      "02-active-workout.png",
      "03-history.png",
      "04-coach.png",
      "05-pr-share-card.png",
      "06-paywall.png",
    ];
    withTempDir((dir) => {
      for (const name of captures) {
        fs.writeFileSync(path.join(dir, name), makePng(1320, 2868));
      }
      const before = planScreenshotSync({ directory: dir, displayType: "AUTO" });
      assert.equal(before.ok, true, before.errors.join("; "));
      assert.deepEqual(before.plan.screenshots.map((shot) => shot.fileName), captures);

      // Mirrors the "Add committed store screenshots" step in asc-release.yml.
      for (const name of fs.readdirSync(committed).filter((n) => n.endsWith(".png.b64"))) {
        const decoded = Buffer.from(fs.readFileSync(path.join(committed, name), "utf8"), "base64");
        fs.writeFileSync(path.join(dir, name.slice(0, -".b64".length)), decoded);
      }
      const after = planScreenshotSync({ directory: dir, displayType: "AUTO" });
      assert.equal(after.ok, true, after.errors.join("; "));
      assert.equal(after.plan.displayType, "APP_IPHONE_67");
      assert.deepEqual(after.plan.screenshots.map((shot) => shot.fileName), [
        "00-log-every-set.png",
        ...captures,
      ]);
      assert.equal(after.plan.screenshots[0].checksum, "41dd69c3ab95200e87058baa4dd2a197");
    });
  });

  it("fails closed when the screenshot source has no captures the planner would find", () => {
    const repoRoot = path.resolve(path.dirname(new URL(import.meta.url).pathname), "../..");
    const workflow = fs.readFileSync(path.join(repoRoot, ".github/workflows/asc-release.yml"), "utf8");
    const stepStart = workflow.indexOf("      - name: Add committed store screenshots\n");
    const runStart = workflow.indexOf("      - name: Run App Store Connect action\n");
    const step = workflow.slice(stepStart, runStart);
    const marker = "        run: |\n";
    const script = step
      .slice(step.indexOf(marker) + marker.length)
      .split("\n")
      .map((line) => (line.startsWith("          ") ? line.slice(10) : line))
      .join("\n");
    const captures = [
      "01-readiness.png",
      "02-active-workout.png",
      "03-history.png",
      "04-coach.png",
      "05-pr-share-card.png",
      "06-paywall.png",
    ];
    const listFiles = (dir) =>
      fs.readdirSync(dir, { recursive: true })
        .map(String)
        .filter((name) => fs.statSync(path.join(dir, name)).isFile())
        .sort();
    const runStep = (env) =>
      spawnSync("bash", ["-c", script], {
        cwd: repoRoot,
        env: { ...process.env, SCREENSHOTS_RUN_ID: "", SCREENSHOTS_DIR: "", ...env },
        encoding: "utf8",
      });

    const failures = [
      {
        label: "empty artifact folder",
        artifact: true,
        setup: () => {},
      },
      {
        label: "screenshots_dir with no PNGs",
        artifact: false,
        setup: (dir) => fs.writeFileSync(path.join(dir, "notes.txt"), "no captures"),
      },
      {
        label: "artifact folder containing only an empty nested folder",
        artifact: true,
        setup: (dir) => fs.mkdirSync(path.join(dir, "carbide-screenshots")),
      },
      {
        label: "captures only in two nested folders",
        artifact: true,
        setup: (dir) => {
          fs.mkdirSync(path.join(dir, "a"));
          fs.mkdirSync(path.join(dir, "b"));
          fs.writeFileSync(path.join(dir, "a", captures[0]), makePng(1320, 2868));
          fs.writeFileSync(path.join(dir, "b", captures[1]), makePng(1320, 2868));
        },
      },
    ];
    for (const failure of failures) {
      withTempDir((root) => {
        const dir = failure.artifact ? path.join(root, "asc-screenshots") : root;
        fs.mkdirSync(dir, { recursive: true });
        failure.setup(dir);
        const before = listFiles(dir);
        const planned = planScreenshotSync({ directory: dir, displayType: "AUTO" });
        assert.equal(planned.ok, false, `${failure.label}: planner should reject this source`);
        const result = failure.artifact
          ? runStep({ SCREENSHOTS_RUN_ID: "52537160594", RUNNER_TEMP: root })
          : runStep({ SCREENSHOTS_DIR: dir });
        assert.notEqual(result.status, 0, `${failure.label}: step should fail`);
        assert.match(result.stderr, /No \.png screenshots found/, failure.label);
        assert.deepEqual(listFiles(dir), before, `${failure.label}: step must inject nothing`);
      });
    }

    const successes = [
      { label: "flat screenshots_dir", artifact: false, sub: "" },
      { label: "nested artifact folder", artifact: true, sub: "carbide-screenshots" },
    ];
    for (const success of successes) {
      withTempDir((root) => {
        const dir = success.artifact ? path.join(root, "asc-screenshots") : root;
        const target = path.join(dir, success.sub);
        fs.mkdirSync(target, { recursive: true });
        for (const name of captures) {
          fs.writeFileSync(path.join(target, name), makePng(1320, 2868));
        }
        const result = success.artifact
          ? runStep({ SCREENSHOTS_RUN_ID: "52537160594", RUNNER_TEMP: root })
          : runStep({ SCREENSHOTS_DIR: dir });
        assert.equal(result.status, 0, `${success.label}: ${result.stderr}`);
        const planned = planScreenshotSync({ directory: dir, displayType: "AUTO" });
        assert.equal(planned.ok, true, planned.errors.join("; "));
        assert.deepEqual(
          planned.plan.screenshots.map((shot) => shot.fileName),
          ["00-log-every-set.png", ...captures],
          success.label
        );
        assert.equal(planned.plan.screenshots[0].checksum, "41dd69c3ab95200e87058baa4dd2a197");
      });
    }
  });

  it("adds committed store screenshots only when a screenshots input is set", () => {
    const repoRoot = path.resolve(path.dirname(new URL(import.meta.url).pathname), "../..");
    const workflow = fs.readFileSync(path.join(repoRoot, ".github/workflows/asc-release.yml"), "utf8");
    const stepStart = workflow.indexOf("      - name: Add committed store screenshots\n");
    assert.notEqual(stepStart, -1);
    const runStart = workflow.indexOf("      - name: Run App Store Connect action\n");
    assert.ok(stepStart < runStart, "store screenshots are copied before the App Store Connect action");
    const step = workflow.slice(stepStart, runStart);
    assert.match(
      step,
      /if: github\.event_name == 'workflow_dispatch' && \(inputs\.screenshots_run_id != '' \|\| inputs\.screenshots_dir != ''\)/
    );
    assert.match(step, /store-assets\/screenshots/);
    // The screenshot directory passed to the script is unchanged.
    assert.ok(
      workflow.includes(
        "ASC_SCREENSHOTS_DIR: ${{ github.event_name == 'workflow_dispatch' && inputs.screenshots_run_id != '' && format('{0}/asc-screenshots', runner.temp) || (github.event_name == 'workflow_dispatch' && inputs.screenshots_dir || '') }}"
      )
    );
    const options = readOptions({ ASC_ACTION: "submit", ASC_DRY_RUN: "1" });
    assert.equal(options.screenshotsDir, null);
  });

  it("treats COMPLETE as the only successful screenshot delivery state", () => {
    assert.deepEqual(
      interpretScreenshotDeliveryState({ assetDeliveryState: { state: "UPLOAD_COMPLETE", errors: [] } }),
      { done: false, ok: false, state: "UPLOAD_COMPLETE", reason: null }
    );
    assert.deepEqual(
      interpretScreenshotDeliveryState({ assetDeliveryState: { state: "COMPLETE", errors: [] } }),
      { done: true, ok: true, state: "COMPLETE", reason: null }
    );
    const failed = interpretScreenshotDeliveryState({
      assetDeliveryState: {
        state: "FAILED",
        errors: [{ code: "IMAGE_INCORRECT_DIMENSIONS", description: "The dimensions are invalid." }],
      },
    });
    assert.equal(failed.done, true);
    assert.equal(failed.ok, false);
    assert.match(failed.reason, /dimensions are invalid/);
  });
});

function ascConflict({ status = 409, method = "POST", path, code, detail }) {
  const err = new Error(`ASC ${status} ${method} ${path}: ${code}: ${detail}`);
  err.status = status;
  err.method = method;
  err.url = path;
  err.body = { errors: [{ code, detail }] };
  return err;
}

const ES_MX_DESIRED = {
  name: "Carbide: Diario de Pesas",
  subtitle: "Rutinas, fuerza y series",
  privacyPolicyUrl: "https://cianfrocco4.github.io/FitLog/privacy-policy.html",
  description: "Carbide es el registro de entrenamientos",
  keywords: "planner,bodybuilding",
  promotionalText: "Nuevo: Inicio más tranquilo",
  supportUrl: "https://cianfrocco4.github.io/FitLog/support.html",
  marketingUrl: "https://cianfrocco4.github.io/FitLog/",
  whatsNew: "Carbide 1.5",
};

function localeOf(resource) {
  return String(resource?.attributes?.locale || "");
}

function createMockAsc({
  appInfoLocalizations = [],
  versionLocalizations = [],
  autoCreateVersionLocalization = false,
  hideAutoCreatedUntilDuplicatePost = false,
  versionPostError = null,
  appInfoPostError = null,
  paginateVersionLocalizations = false,
} = {}) {
  const state = {
    appInfoLocalizations: appInfoLocalizations.map((item) => ({ ...item, attributes: { ...item.attributes } })),
    versionLocalizations: versionLocalizations.map((item) => ({
      ...item,
      attributes: { ...item.attributes },
      hidden: Boolean(item.hidden),
    })),
    calls: [],
  };

  function visibleVersionLocalizations() {
    return state.versionLocalizations.filter((item) => !item.hidden);
  }

  function page(items, path) {
    if (!paginateVersionLocalizations || !path.includes("appStoreVersionLocalizations") || path.includes("cursor=")) {
      const start = path.includes("cursor=") ? 1 : 0;
      if (paginateVersionLocalizations && path.includes("appStoreVersionLocalizations")) {
        return {
          data: items.slice(start, start + 1),
          links: start + 1 < items.length
            ? { next: "/v1/appStoreVersions/ver-1/appStoreVersionLocalizations?limit=200&cursor=2" }
            : {},
        };
      }
      return { data: items, links: {} };
    }
    return {
      data: items.slice(0, 1),
      links: items.length > 1
        ? { next: "/v1/appStoreVersions/ver-1/appStoreVersionLocalizations?limit=200&cursor=2" }
        : {},
    };
  }

  async function request(path, options = {}) {
    const method = options.method || "GET";
    state.calls.push({ method, path, attributes: options.body?.data?.attributes || null });

    if (method === "GET" && path.includes("/appInfoLocalizations")) {
      return { data: state.appInfoLocalizations, links: {} };
    }
    if (method === "GET" && path.includes("/appStoreVersionLocalizations") && !path.includes("/appScreenshotSets")) {
      return page(visibleVersionLocalizations(), path);
    }
    if (method === "POST" && path === "/v1/appInfoLocalizations") {
      if (appInfoPostError) throw appInfoPostError;
      const locale = options.body.data.attributes.locale;
      const duplicate = state.appInfoLocalizations.find(
        (item) => localeOf(item).toLowerCase() === locale.toLowerCase()
      );
      if (duplicate) {
        throw ascConflict({
          path,
          code: "ENTITY_ERROR.ATTRIBUTE.INVALID.DUPLICATE",
          detail: `Entity with locale: ${locale} already exists. Try updating.`,
        });
      }
      const created = {
        id: `ail-${locale}`,
        type: "appInfoLocalizations",
        attributes: { ...options.body.data.attributes },
      };
      state.appInfoLocalizations.push(created);
      if (autoCreateVersionLocalization) {
        state.versionLocalizations.push({
          id: `avl-${locale}`,
          type: "appStoreVersionLocalizations",
          hidden: hideAutoCreatedUntilDuplicatePost,
          attributes: {
            locale,
            description: null,
            keywords: null,
            promotionalText: null,
            supportUrl: null,
            marketingUrl: null,
            whatsNew: null,
          },
        });
      }
      return { data: created };
    }
    if (method === "POST" && path === "/v1/appStoreVersionLocalizations") {
      if (versionPostError) throw versionPostError;
      const locale = options.body.data.attributes.locale;
      const duplicate = state.versionLocalizations.find(
        (item) => localeOf(item).toLowerCase() === locale.toLowerCase()
      );
      if (duplicate) {
        duplicate.hidden = false;
        throw ascConflict({
          path,
          code: "ENTITY_ERROR.ATTRIBUTE.INVALID.DUPLICATE",
          detail: `Entity with locale: ${locale} already exists. Try updating.`,
        });
      }
      const created = {
        id: `avl-${locale}`,
        type: "appStoreVersionLocalizations",
        attributes: { ...options.body.data.attributes },
      };
      state.versionLocalizations.push(created);
      return { data: created };
    }
    if (method === "PATCH" && path.startsWith("/v1/appInfoLocalizations/")) {
      const id = decodeURIComponent(path.slice("/v1/appInfoLocalizations/".length));
      const current = state.appInfoLocalizations.find((item) => item.id === id);
      if (!current) throw new Error(`missing appInfoLocalization ${id}`);
      Object.assign(current.attributes, options.body.data.attributes);
      return { data: current };
    }
    if (method === "PATCH" && path.startsWith("/v1/appStoreVersionLocalizations/")) {
      const id = decodeURIComponent(path.slice("/v1/appStoreVersionLocalizations/".length));
      const current = state.versionLocalizations.find((item) => item.id === id);
      if (!current) throw new Error(`missing appStoreVersionLocalization ${id}`);
      current.hidden = false;
      Object.assign(current.attributes, options.body.data.attributes);
      return { data: current };
    }
    throw new Error(`unexpected ${method} ${path}`);
  }

  return { request, state };
}

function mutationCalls(state, method, path) {
  return state.calls.filter((call) => call.method === method && call.path === path);
}

describe("findLocalization", () => {
  it("matches locales case-insensitively", () => {
    const found = findLocalization(
      [{ id: "avl-es", attributes: { locale: "es-mx" } }],
      "es-MX"
    );
    assert.equal(found.id, "avl-es");
  });
});

describe("isDuplicateLocaleConflict", () => {
  it("recognizes the App Store Connect duplicate-locale 409", () => {
    assert.equal(isDuplicateLocaleConflict(ascConflict({
      path: "/v1/appStoreVersionLocalizations",
      code: "ENTITY_ERROR.ATTRIBUTE.INVALID.DUPLICATE",
      detail: "Entity with locale: es-MX already exists. Try updating.",
    })), true);
  });

  it("rejects a non-duplicate 409 and other status codes", () => {
    assert.equal(isDuplicateLocaleConflict(ascConflict({
      path: "/v1/appStoreVersionLocalizations",
      code: "ENTITY_ERROR.RELATIONSHIP.INVALID",
      detail: "The version is not in an editable state.",
    })), false);
    assert.equal(isDuplicateLocaleConflict(ascConflict({
      status: 500,
      path: "/v1/appStoreVersionLocalizations",
      code: "UNEXPECTED_ERROR",
      detail: "Internal Server Error",
    })), false);
  });
});

describe("idempotent multi-locale metadata sync", () => {
  it("re-fetches and patches an appStoreVersionLocalization auto-created by POST appInfoLocalizations", async () => {
    const mock = createMockAsc({
      appInfoLocalizations: [{
        id: "ail-en",
        attributes: { locale: "en-US", name: "Carbide: AI Workout & Gym Log" },
      }],
      versionLocalizations: [{
        id: "avl-en",
        attributes: { locale: "en-US", description: "English description" },
      }],
      autoCreateVersionLocalization: true,
    });

    const result = await applyMetadataSync(mock.request, {
      appInfoId: "info-1",
      versionId: "ver-1",
      locale: "es-MX",
      desired: ES_MX_DESIRED,
      includeWhatsNew: true,
      log() {},
    });

    assert.equal(result.appInfo.action, "created");
    assert.equal(result.versionLocalization.action, "updated");
    assert.equal(result.versionLocalization.id, "avl-es-MX");
    assert.equal(mutationCalls(mock.state, "POST", "/v1/appStoreVersionLocalizations").length, 0);
    const patch = mutationCalls(mock.state, "PATCH", "/v1/appStoreVersionLocalizations/avl-es-MX")[0];
    assert.ok(patch);
    assert.equal(patch.attributes.description, ES_MX_DESIRED.description);
    assert.equal(patch.attributes.whatsNew, ES_MX_DESIRED.whatsNew);
    const stored = mock.state.versionLocalizations.find((item) => item.id === "avl-es-MX");
    assert.equal(stored.attributes.keywords, ES_MX_DESIRED.keywords);
  });

  it("falls back to re-fetch and PATCH when POST appStoreVersionLocalizations returns a duplicate 409", async () => {
    const mock = createMockAsc({
      appInfoLocalizations: [{
        id: "ail-es",
        attributes: {
          locale: "es-MX",
          name: ES_MX_DESIRED.name,
          subtitle: ES_MX_DESIRED.subtitle,
          privacyPolicyUrl: ES_MX_DESIRED.privacyPolicyUrl,
        },
      }],
      versionLocalizations: [{
        id: "avl-es-MX",
        hidden: true,
        attributes: {
          locale: "es-MX",
          description: null,
          keywords: null,
          promotionalText: null,
          supportUrl: null,
          marketingUrl: null,
          whatsNew: null,
        },
      }],
      hideAutoCreatedUntilDuplicatePost: true,
    });

    const result = await applyMetadataSync(mock.request, {
      appInfoId: "info-1",
      versionId: "ver-1",
      locale: "es-MX",
      desired: ES_MX_DESIRED,
      includeWhatsNew: true,
      appInfoLocalization: mock.state.appInfoLocalizations[0],
      versionLocalization: null,
      log() {},
    });

    assert.equal(result.versionLocalization.action, "updated");
    assert.equal(result.versionLocalization.id, "avl-es-MX");
    assert.equal(mutationCalls(mock.state, "POST", "/v1/appStoreVersionLocalizations").length, 1);
    const patch = mutationCalls(mock.state, "PATCH", "/v1/appStoreVersionLocalizations/avl-es-MX")[0];
    assert.ok(patch);
    assert.equal(patch.attributes.description, ES_MX_DESIRED.description);
    assert.equal(
      mock.state.versionLocalizations.find((item) => item.id === "avl-es-MX").attributes.whatsNew,
      ES_MX_DESIRED.whatsNew
    );
  });

  it("still throws a non-duplicate 409 from POST appStoreVersionLocalizations", async () => {
    const conflict = ascConflict({
      path: "/v1/appStoreVersionLocalizations",
      code: "ENTITY_ERROR.RELATIONSHIP.INVALID",
      detail: "The version is not in an editable state.",
    });
    const mock = createMockAsc({
      appInfoLocalizations: [{
        id: "ail-es",
        attributes: {
          locale: "es-MX",
          name: ES_MX_DESIRED.name,
          subtitle: ES_MX_DESIRED.subtitle,
          privacyPolicyUrl: ES_MX_DESIRED.privacyPolicyUrl,
        },
      }],
      versionPostError: conflict,
    });

    await assert.rejects(
      () => applyMetadataSync(mock.request, {
        appInfoId: "info-1",
        versionId: "ver-1",
        locale: "es-MX",
        desired: ES_MX_DESIRED,
        includeWhatsNew: true,
        log() {},
      }),
      (err) => {
        assert.equal(err, conflict);
        assert.equal(err.status, 409);
        assert.match(err.message, /ENTITY_ERROR.RELATIONSHIP.INVALID/);
        return true;
      }
    );
    assert.equal(
      mock.state.calls.some((call) => call.method === "PATCH" && call.path.startsWith("/v1/appStoreVersionLocalizations/")),
      false
    );
  });

  it("still throws a 5xx from POST appStoreVersionLocalizations", async () => {
    const serverError = ascConflict({
      status: 500,
      path: "/v1/appStoreVersionLocalizations",
      code: "UNEXPECTED_ERROR",
      detail: "Internal Server Error",
    });
    const mock = createMockAsc({
      appInfoLocalizations: [{
        id: "ail-es",
        attributes: {
          locale: "es-MX",
          name: ES_MX_DESIRED.name,
          subtitle: ES_MX_DESIRED.subtitle,
          privacyPolicyUrl: ES_MX_DESIRED.privacyPolicyUrl,
        },
      }],
      versionPostError: serverError,
    });

    await assert.rejects(
      () => applyMetadataSync(mock.request, {
        appInfoId: "info-1",
        versionId: "ver-1",
        locale: "es-MX",
        desired: ES_MX_DESIRED,
        log() {},
      }),
      (err) => err === serverError
    );
  });

  it("fails clearly when a duplicate 409 is not followed by the locale on re-fetch", async () => {
    const mock = createMockAsc({
      appInfoLocalizations: [{
        id: "ail-es",
        attributes: {
          locale: "es-MX",
          name: ES_MX_DESIRED.name,
          subtitle: ES_MX_DESIRED.subtitle,
          privacyPolicyUrl: ES_MX_DESIRED.privacyPolicyUrl,
        },
      }],
    });
    const original = mock.request;
    mock.request = async (path, options = {}) => {
      if ((options.method || "GET") === "POST" && path === "/v1/appStoreVersionLocalizations") {
        throw ascConflict({
          path,
          code: "ENTITY_ERROR.ATTRIBUTE.INVALID.DUPLICATE",
          detail: "Entity with locale: es-MX already exists. Try updating.",
        });
      }
      return original(path, options);
    };

    await assert.rejects(
      () => applyMetadataSync(mock.request, {
        appInfoId: "info-1",
        versionId: "ver-1",
        locale: "es-MX",
        desired: ES_MX_DESIRED,
        log() {},
      }),
      /duplicate es-MX appStoreVersionLocalization, but a re-fetch did not return that locale/
    );
  });

  it("recovers a duplicate appInfoLocalization 409 by re-fetching and patching", async () => {
    const mock = createMockAsc({
      appInfoLocalizations: [],
      versionLocalizations: [],
    });
    const original = mock.request;
    let hideAppInfo = true;
    mock.request = async (path, options = {}) => {
      const method = options.method || "GET";
      if (method === "GET" && path.includes("/appInfoLocalizations") && hideAppInfo) {
        mock.state.calls.push({ method, path, attributes: null });
        return { data: [], links: {} };
      }
      if (method === "POST" && path === "/v1/appInfoLocalizations") {
        hideAppInfo = false;
        mock.state.appInfoLocalizations.push({
          id: "ail-es-MX",
          attributes: { locale: "es-MX", name: "Old name", subtitle: "Old subtitle", privacyPolicyUrl: null },
        });
        mock.state.calls.push({ method, path, attributes: options.body.data.attributes });
        throw ascConflict({
          path,
          code: "ENTITY_ERROR.ATTRIBUTE.INVALID.DUPLICATE",
          detail: "Entity with locale: es-MX already exists. Try updating.",
        });
      }
      return original(path, options);
    };

    const result = await applyMetadataSync(mock.request, {
      appInfoId: "info-1",
      versionId: "ver-1",
      locale: "es-MX",
      desired: ES_MX_DESIRED,
      log() {},
    });
    assert.equal(result.appInfo.action, "updated");
    assert.equal(result.appInfo.id, "ail-es-MX");
    assert.equal(
      mock.state.appInfoLocalizations[0].attributes.name,
      ES_MX_DESIRED.name
    );
  });

  it("follows localization pagination so a later-page locale is patched", async () => {
    const mock = createMockAsc({
      versionLocalizations: [
        { id: "avl-en", attributes: { locale: "en-US", whatsNew: "Old English" } },
        { id: "avl-es", attributes: { locale: "es-MX", whatsNew: "Notas viejas" } },
      ],
      paginateVersionLocalizations: true,
    });
    const listed = await fetchVersionLocalizations(mock.request, "ver-1");
    assert.deepEqual(listed.map((item) => item.id), ["avl-en", "avl-es"]);

    const result = await upsertWhatsNew(mock.request, "ver-1", "es-MX", "Carbide 1.5", { log() {} });
    assert.equal(result.action, "updated");
    assert.equal(result.id, "avl-es");
    assert.equal(mutationCalls(mock.state, "POST", "/v1/appStoreVersionLocalizations").length, 0);
  });
});
