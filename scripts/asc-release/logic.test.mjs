import assert from "node:assert/strict";
import fs from "node:fs";
import { describe, it } from "node:test";

import {
  buildCheckReport,
  compareBuildNumbers,
  formatCheckReport,
  isFirstAppStoreRelease,
  normalizeBuild,
  normalizeBuilds,
  normalizeVersion,
  parseWhatsNew,
  planRelease,
  planSubmit,
  readOptions,
  selectBuild,
} from "./logic.mjs";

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
    const topHeading = parseWhatsNew(beforeTopHeading, { marketingVersion: "1.0.2" });
    assert.equal(topHeading.text, null);
    assert.equal(topHeading.matched, true);
    assert.match(topHeading.reason, /not closed/);

    const beforeInfoFence = [
      "## What's new – 1.0.2",
      "",
      "```",
      "Bug fixes",
      "",
      "# Appendix",
      "",
      "```text",
      "Unrelated",
      "```",
    ].join("\n");
    const infoFence = parseWhatsNew(beforeInfoFence, { marketingVersion: "1.0.2" });
    assert.equal(infoFence.text, null);
    assert.equal(infoFence.matched, true);
    assert.match(infoFence.reason, /not closed/);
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
