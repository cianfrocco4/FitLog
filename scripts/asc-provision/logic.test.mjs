import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  APP_BUNDLE_IDENTIFIER,
  LIVE_ACTIVITY_IDENTIFIER,
  PORTAL_APP_GROUP_NOTE,
  WIDGETS_IDENTIFIER,
  buildSummary,
  bundleIdCreatePayload,
  capabilityCreatePayload,
  collectExportErrorBlocks,
  formatArtifacts,
  formatBuildAction,
  formatCallError,
  formatIssues,
  fileNameLooksLikeLog,
  formatLogBundleInspection,
  formatPlan,
  hasCapability,
  lineMatchesExportError,
  shouldScanLogFile,
  parseDownloadLogBundle,
  parseDryRun,
  permissionHint,
  planProvisioning,
  readAscCredentials,
  readOptions,
  selectLogBundleArtifact,
} from "./logic.mjs";

function bundle(identifier, overrides = {}) {
  return {
    id: overrides.id || `id-${identifier}`,
    identifier,
    name: overrides.name || identifier,
    platform: overrides.platform || "IOS",
    seedId: overrides.seedId || "SEED",
  };
}

describe("readOptions", () => {
  it("defaults dry_run to true and keeps the default Xcode Cloud action id", () => {
    const options = readOptions({});
    assert.equal(options.dryRun, true);
    assert.equal(options.downloadLogBundle, true);
    assert.equal(options.ciBuildActionId, "9b6fef3d-ae89-4220-a94f-6273915087ae");
  });

  it("treats a blank ci_build_action_id as skip", () => {
    const options = readOptions({ CI_BUILD_ACTION_ID: "  ", ASC_PROVISION_DRY_RUN: "false" });
    assert.equal(options.dryRun, false);
    assert.equal(options.ciBuildActionId, "");
  });

  it("rejects an unknown dry_run value", () => {
    assert.throws(() => parseDryRun("maybe"), /dry_run must be true or false/);
  });

  it("defaults download_log_bundle to true and accepts an explicit false", () => {
    assert.equal(parseDownloadLogBundle(undefined), true);
    assert.equal(readOptions({ ASC_PROVISION_DOWNLOAD_LOG_BUNDLE: "false" }).downloadLogBundle, false);
    assert.equal(readOptions({ DOWNLOAD_LOG_BUNDLE: "0" }).downloadLogBundle, false);
  });
});

describe("readAscCredentials", () => {
  it("prefers the APP_STORE_CONNECT_* names used by asc-release.yml", () => {
    const credentials = readAscCredentials({
      APP_STORE_CONNECT_ISSUER_ID: "issuer-primary",
      APP_STORE_CONNECT_KEY_ID: "key-primary",
      APP_STORE_CONNECT_PRIVATE_KEY: "pem-primary",
      ASC_ISSUER_ID: "issuer-fallback",
      ASC_KEY_ID: "key-fallback",
      ASC_PRIVATE_KEY: "pem-fallback",
    });
    assert.deepEqual(credentials, {
      issuerId: "issuer-primary",
      keyId: "key-primary",
      privateKey: "pem-primary",
    });
  });

  it("falls back to ASC_* when the APP_STORE_CONNECT_* values are unset", () => {
    const credentials = readAscCredentials({
      ASC_ISSUER_ID: "issuer-fallback",
      ASC_KEY_ID: "key-fallback",
      ASC_PRIVATE_KEY: "pem-fallback",
    });
    assert.deepEqual(credentials, {
      issuerId: "issuer-fallback",
      keyId: "key-fallback",
      privateKey: "pem-fallback",
    });
  });

  it("names the missing credential without printing secret values", () => {
    assert.throws(
      () => readAscCredentials({ APP_STORE_CONNECT_KEY_ID: "secret-value" }),
      (err) => {
        assert.match(err.message, /APP_STORE_CONNECT_ISSUER_ID \(or ASC_ISSUER_ID\)/);
        assert.match(err.message, /APP_STORE_CONNECT_PRIVATE_KEY \(or ASC_PRIVATE_KEY\)/);
        assert.doesNotMatch(err.message, /secret-value/);
        return true;
      }
    );
  });
});

describe("planProvisioning dry-run", () => {
  it("plans both extension Bundle IDs and APP_GROUPS when neither exists", () => {
    const plan = planProvisioning({
      bundleIds: [bundle(APP_BUNDLE_IDENTIFIER, { id: "app-1" })],
      widgetsCapabilities: [],
      dryRun: true,
    });
    assert.equal(plan.noop, false);
    assert.deepEqual(
      plan.missing.map((item) => item.identifier),
      [LIVE_ACTIVITY_IDENTIFIER, WIDGETS_IDENTIFIER]
    );
    const bundlePlans = plan.mutations.filter((item) => item.path === "/v1/bundleIds");
    assert.equal(bundlePlans.length, 2);
    assert.deepEqual(bundlePlans[0].payload, bundleIdCreatePayload({
      identifier: LIVE_ACTIVITY_IDENTIFIER,
      name: "Carbide Live Activity",
      platform: "IOS",
    }));
    assert.deepEqual(bundlePlans[1].payload, bundleIdCreatePayload({
      identifier: WIDGETS_IDENTIFIER,
      name: "Carbide Widgets",
      platform: "IOS",
    }));
    assert.match(bundlePlans[0].planText, /^PLAN: POST \/v1\/bundleIds/);
    assert.match(bundlePlans[0].planText, /"identifier": "com.acianfrocco.FitLog.LiveActivity"/);
    assert.match(bundlePlans[0].planText, /"name": "Carbide Live Activity"/);
    assert.match(bundlePlans[0].planText, /"platform": "IOS"/);
    const capabilityPlan = plan.mutations.find((item) => item.path === "/v1/bundleIdCapabilities");
    assert.equal(capabilityPlan.payload.data.attributes.capabilityType, "APP_GROUPS");
    assert.match(capabilityPlan.planText, /^PLAN: POST \/v1\/bundleIdCapabilities/);
    assert.equal(
      plan.mutations.every((item) => item.method === "POST"),
      true
    );
  });

  it("plans APP_GROUPS when Widgets exists without that capability", () => {
    const plan = planProvisioning({
      bundleIds: [
        bundle(APP_BUNDLE_IDENTIFIER, { id: "app-1" }),
        bundle(LIVE_ACTIVITY_IDENTIFIER, { id: "live-1" }),
        bundle(WIDGETS_IDENTIFIER, { id: "widgets-1" }),
      ],
      widgetsCapabilities: [{ capabilityType: "HEALTHKIT" }],
      dryRun: true,
    });
    assert.equal(plan.missing.length, 0);
    assert.equal(plan.widgetsHasAppGroups, false);
    assert.equal(plan.mutations.length, 1);
    assert.equal(plan.mutations[0].path, "/v1/bundleIdCapabilities");
    assert.deepEqual(
      plan.mutations[0].payload,
      capabilityCreatePayload("widgets-1", "APP_GROUPS")
    );
    assert.match(plan.mutations[0].planText, /"capabilityType": "APP_GROUPS"/);
    assert.match(plan.mutations[0].planText, /"id": "widgets-1"/);
  });

  it("plans the missing Live Activity ID when only Widgets exists without APP_GROUPS", () => {
    const plan = planProvisioning({
      bundleIds: [
        bundle(APP_BUNDLE_IDENTIFIER, { id: "app-1" }),
        bundle(WIDGETS_IDENTIFIER, { id: "widgets-1" }),
      ],
      widgetsCapabilities: [],
      dryRun: true,
    });
    assert.deepEqual(plan.missing.map((item) => item.identifier), [LIVE_ACTIVITY_IDENTIFIER]);
    assert.equal(plan.mutations[0].payload.data.attributes.identifier, LIVE_ACTIVITY_IDENTIFIER);
    assert.equal(plan.mutations[1].path, "/v1/bundleIdCapabilities");
  });

  it("plans no mutations when both extensions exist and APP_GROUPS is enabled", () => {
    const plan = planProvisioning({
      bundleIds: [
        bundle(APP_BUNDLE_IDENTIFIER, { id: "app-1" }),
        bundle(LIVE_ACTIVITY_IDENTIFIER, { id: "live-1" }),
        bundle(WIDGETS_IDENTIFIER, { id: "widgets-1" }),
      ],
      widgetsCapabilities: [
        { capabilityType: "APP_GROUPS" },
        { attributes: { capabilityType: "HEALTHKIT" } },
      ],
      dryRun: true,
    });
    assert.equal(plan.noop, true);
    assert.equal(plan.needsAppGroups, false);
    assert.deepEqual(plan.mutations, []);
    assert.equal(hasCapability(plan.inspected[WIDGETS_IDENTIFIER] ? [{ capabilityType: "APP_GROUPS" }] : [], "APP_GROUPS"), true);
  });
});

describe("Xcode Cloud formatting", () => {
  it("prints build action name, type, progress, status, and issue counts", () => {
    const text = formatBuildAction({
      id: "44a932d8-bf49-4fcf-8f4c-4eb6e9a6ee48",
      attributes: {
        name: "Archive - iOS",
        actionType: "ARCHIVE",
        executionProgress: "COMPLETE",
        completionStatus: "FAILED",
        issueCounts: { errors: 1, warnings: 2, testFailures: 0, analyzerWarnings: 0 },
      },
    });
    assert.match(text, /name=Archive - iOS/);
    assert.match(text, /actionType=ARCHIVE/);
    assert.match(text, /executionProgress=COMPLETE/);
    assert.match(text, /completionStatus=FAILED/);
    assert.match(text, /"errors":1/);
  });

  it("prints every issue field so the export error is visible", () => {
    const text = formatIssues([
      {
        id: "issue-1",
        attributes: {
          issueType: "ERROR",
          category: "EXPORT",
          message: "Provisioning profile doesn't include the App Groups entitlement.",
          fileSource: { path: "FitLogWidgets/FitLogWidgets.entitlements", lineNumber: 7 },
        },
      },
      {
        attributes: {
          issueType: "WARNING",
          category: null,
          message: "Another warning",
          fileSource: null,
        },
      },
    ]);
    assert.match(text, /Xcode Cloud issues \(2\)/);
    assert.match(text, /issueType=ERROR category=EXPORT/);
    assert.match(text, /Provisioning profile doesn't include the App Groups entitlement/);
    assert.match(text, /fileSource=FitLogWidgets\/FitLogWidgets.entitlements:7/);
    assert.match(text, /issueType=WARNING category=null message=Another warning fileSource=\(none\)/);
  });

  it("prints artifact name, fileType, and fileSize without binary contents", () => {
    const text = formatArtifacts([
      {
        id: "art-1",
        attributes: {
          fileName: "FitLog.ipa",
          fileType: "ARCHIVE_EXPORT",
          fileSize: 12345678,
          downloadUrl: "https://example.invalid/secret-bytes",
        },
      },
    ]);
    assert.match(text, /name=FitLog.ipa fileType=ARCHIVE_EXPORT fileSize=12345678/);
    assert.doesNotMatch(text, /secret-bytes/);
    assert.doesNotMatch(text, /downloadUrl/);
  });
});

describe("403 permission-error handling and summary", () => {
  it("formats the exact HTTP status, method, path, and API detail", () => {
    const line = formatCallError({
      status: 403,
      method: "POST",
      path: "/v1/bundleIds",
      detail: "FORBIDDEN_ERROR: The API key does not have permission.",
    });
    assert.equal(
      line,
      "HTTP 403 POST /v1/bundleIds: FORBIDDEN_ERROR: The API key does not have permission."
    );
    assert.match(permissionHint(403, { mutation: "bundleIds" }), /Admin role/);
    assert.match(permissionHint(403, { mutation: "bundleIdCapabilities" }), /Admin role/);
    assert.equal(permissionHint(404, { mutation: "bundleIds" }), null);
  });

  it("summarizes automatic successes, 403 gaps, and the remaining portal note", () => {
    const text = buildSummary({
      dryRun: false,
      succeeded: [
        "Read ciBuildAction 9b6fef3d-ae89-4220-a94f-6273915087ae",
        "Listed 1 Bundle ID(s)",
      ],
      permissionGaps: [
        "HTTP 403 POST /v1/bundleIds: FORBIDDEN_ERROR: not allowed — The ASC API key needs the Admin role to create Bundle IDs, or create the identifier manually in Apple Developer Portal.",
      ],
      errors: ["HTTP 404 GET /v1/ciBuildActions/missing: NOT_FOUND: no such action"],
    });
    assert.match(text, /Succeeded automatically via ASC API:/);
    assert.match(text, /Read ciBuildAction 9b6fef3d-ae89-4220-a94f-6273915087ae/);
    assert.match(text, /HTTP 403 permission gaps:/);
    assert.match(text, /HTTP 403 POST \/v1\/bundleIds/);
    assert.match(text, /Admin role/);
    assert.match(text, /HTTP 404 GET \/v1\/ciBuildActions\/missing/);
    assert.match(text, /Remaining 1-click portal note:/);
    assert.equal(text.includes(PORTAL_APP_GROUP_NOTE), true);
    assert.match(text, /group.com.acianfrocco.FitLog.shared/);
    assert.match(text, /Certificates, Identifiers & Profiles/);
  });

  it("prints PLAN lines with the exact capability payload", () => {
    const payload = capabilityCreatePayload("widgets-1");
    const text = formatPlan("POST", "/v1/bundleIdCapabilities", payload);
    assert.equal(
      text,
      [
        "PLAN: POST /v1/bundleIdCapabilities",
        JSON.stringify(payload, null, 2),
      ].join("\n")
    );
  });
});

describe("LOG_BUNDLE artifact selection and export error scanning", () => {
  it("prefers an exact LOG_BUNDLE with a downloadUrl over a filename fallback", () => {
    const selected = selectLogBundleArtifact([
      {
        id: "ipa",
        attributes: {
          fileName: "FitLog.ipa",
          fileType: "ARCHIVE_EXPORT",
          downloadUrl: "https://example.invalid/ipa",
        },
      },
      {
        id: "fallback-log",
        attributes: {
          fileName: "xcodebuild.log",
          fileType: "RESULT_BUNDLE",
          downloadUrl: "https://example.invalid/fallback",
        },
      },
      {
        id: "bundle",
        attributes: {
          fileName: "FitLog-logs.zip",
          fileType: "LOG_BUNDLE",
          fileSize: 2048,
          downloadUrl: "https://example.invalid/presigned-log-bundle",
        },
      },
    ]);
    assert.equal(selected.id, "bundle");
    assert.equal(selected.attributes.fileType, "LOG_BUNDLE");
  });

  it("falls back to a filename containing log when LOG_BUNDLE is missing", () => {
    const selected = selectLogBundleArtifact([
      {
        id: "ipa",
        attributes: {
          fileName: "FitLog.ipa",
          fileType: "ARCHIVE_EXPORT",
          downloadUrl: "https://example.invalid/ipa",
        },
      },
      {
        id: "named-log",
        attributes: {
          fileName: "Archive-logs.zip",
          fileType: "OTHER",
          downloadUrl: "https://example.invalid/named-log",
        },
      },
    ]);
    assert.equal(selected.id, "named-log");
    assert.equal(fileNameLooksLikeLog("FitLog.ipa"), false);
    assert.equal(fileNameLooksLikeLog("Archive-logs.zip"), true);
  });

  it("ignores LOG_BUNDLE artifacts that have an empty downloadUrl", () => {
    const selected = selectLogBundleArtifact([
      {
        id: "empty",
        attributes: {
          fileName: "logs.zip",
          fileType: "LOG_BUNDLE",
          downloadUrl: "  ",
        },
      },
    ]);
    assert.equal(selected, null);
  });

  it("extracts exportArchive and IDEDistribution error lines with context", () => {
    const text = [
      "Starting export",
      "note: signing",
      "IDEDistribution: step exportArchive",
      "error: exportArchive Provisioning profile doesn't include the entitlement",
      "NSLocalizedDescription = Provisioning profile doesn't include the com.apple.security.application-groups entitlement",
      "NSLocalizedRecoverySuggestion = group.com.acianfrocco.FitLog.shared",
      "Exporting for App Store Distribution failed",
      "Code Signing Error: missing profile",
      "done",
    ].join("\n");
    assert.equal(lineMatchesExportError("error: exportArchive failed"), true);
    const blocks = collectExportErrorBlocks(text, { relativePath: "IDEDistribution.standard.log" });
    assert.equal(blocks.length, 1);
    const printed = blocks[0].lines.map((item) => item.text).join("\n");
    assert.match(printed, /IDEDistribution: step exportArchive/);
    assert.match(printed, /Exporting for App Store Distribution failed/);
    assert.match(printed, /group.com.acianfrocco.FitLog.shared/);
    const formatted = formatLogBundleInspection({
      artifact: {
        attributes: {
          fileName: "FitLog-logs.zip",
          fileType: "LOG_BUNDLE",
          fileSize: 99,
        },
      },
      downloadedBytes: 99,
      matchingFiles: ["IDEDistribution.standard.log"],
      blocks,
    });
    assert.match(formatted, /=== LOG_BUNDLE inspection ===/);
    assert.match(formatted, /Downloaded: FitLog-logs.zip fileType=LOG_BUNDLE size=99 bytes/);
    assert.match(formatted, /IDEDistribution.standard.log/);
    assert.match(formatted, /Exporting for App Store Distribution failed/);
    assert.doesNotMatch(formatted, /downloadUrl/);
  });

  it("scans extensionless log names such as logs", () => {
    assert.equal(shouldScanLogFile("logs"), true);
    assert.equal(shouldScanLogFile("FitLog.ipa"), false);
  });

  it("keeps the export failure when a noisy IDEDistribution log is truncated", () => {
    const lines = [];
    for (let i = 0; i < 80; i += 1) {
      lines.push(`IDEDistribution: progress ${i}`);
    }
    lines.push("error: exportArchive Provisioning profile doesn't include the com.apple.security.application-groups entitlement");
    lines.push("Exporting for App Store Distribution failed");
    const blocks = collectExportErrorBlocks(lines.join("\n"), {
      relativePath: "IDEDistribution.standard.log",
    });
    const formatted = formatLogBundleInspection({
      artifact: {
        attributes: {
          fileName: "FitLog-logs.zip",
          fileType: "LOG_BUNDLE",
          fileSize: 99,
        },
      },
      downloadedBytes: 99,
      matchingFiles: ["IDEDistribution.standard.log"],
      blocks,
      maxOutputLines: 24,
    });
    assert.match(formatted, /Exporting for App Store Distribution failed/);
    assert.match(formatted, /doesn't include the com.apple.security.application-groups entitlement/);
    assert.match(formatted, /truncated at 24 lines/);
  });

  it("keeps a high-signal line that sits at the start of a truncated block", () => {
    const blocks = [
      {
        relativePath: "IDEDistribution.standard.log",
        startLine: 1,
        endLine: 8,
        fingerprint: "start-high-signal",
        priority: 0,
        lines: [
          { lineNumber: 1, text: "Exporting for App Store Distribution failed" },
          { lineNumber: 2, text: "cleanup 1" },
          { lineNumber: 3, text: "cleanup 2" },
          { lineNumber: 4, text: "cleanup 3" },
          { lineNumber: 5, text: "cleanup 4" },
          { lineNumber: 6, text: "cleanup 5" },
          { lineNumber: 7, text: "cleanup 6" },
          { lineNumber: 8, text: "cleanup 7" },
        ],
      },
      {
        relativePath: "xcodebuild-export.log",
        startLine: 40,
        endLine: 41,
        fingerprint: "later-block",
        priority: 0,
        lines: [
          { lineNumber: 40, text: "error: exportArchive Provisioning profile doesn't include the entitlement" },
          { lineNumber: 41, text: "NSLocalizedRecoverySuggestion = group.com.acianfrocco.FitLog.shared" },
        ],
      },
    ];
    const formatted = formatLogBundleInspection({
      artifact: {
        attributes: {
          fileName: "FitLog-logs.zip",
          fileType: "LOG_BUNDLE",
          fileSize: 99,
        },
      },
      downloadedBytes: 99,
      matchingFiles: ["IDEDistribution.standard.log", "xcodebuild-export.log"],
      blocks,
      maxOutputLines: 6,
    });
    assert.match(formatted, /Exporting for App Store Distribution failed/);
    assert.doesNotMatch(formatted, /cleanup 7/);

    const withLaterBlock = formatLogBundleInspection({
      artifact: {
        attributes: {
          fileName: "FitLog-logs.zip",
          fileType: "LOG_BUNDLE",
          fileSize: 99,
        },
      },
      downloadedBytes: 99,
      matchingFiles: ["IDEDistribution.standard.log", "xcodebuild-export.log"],
      blocks,
      maxOutputLines: 12,
    });
    assert.match(withLaterBlock, /Exporting for App Store Distribution failed/);
    assert.match(withLaterBlock, /doesn't include the entitlement/);
  });
});
