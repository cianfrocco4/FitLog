/**
 * Pure planning and formatting for extension Bundle ID provisioning.
 * No network and no secrets. scripts/asc-provision/run.mjs performs the reads/writes.
 */

export const APP_BUNDLE_IDENTIFIER = "com.acianfrocco.FitLog";
export const LIVE_ACTIVITY_IDENTIFIER = "com.acianfrocco.FitLog.LiveActivity";
export const WIDGETS_IDENTIFIER = "com.acianfrocco.FitLog.Widgets";
export const SHARED_APP_GROUP = "group.com.acianfrocco.FitLog.shared";
export const DEFAULT_CI_BUILD_ACTION_ID = "9b6fef3d-ae89-4220-a94f-6273915087ae";

export const LOG_BUNDLE_MAX_BYTES = 50 * 1024 * 1024;
export const LOG_BUNDLE_DOWNLOAD_TIMEOUT_MS = 60_000;
export const LOG_BUNDLE_CONTEXT_LINES = 4;
export const LOG_BUNDLE_MAX_OUTPUT_LINES = 200;
export const LOG_BUNDLE_MAX_SCAN_FILE_BYTES = 8 * 1024 * 1024;
export const LOG_BUNDLE_MAX_BLOCK_LINES = 40;

export const HIGH_SIGNAL_EXPORT_PATTERNS = [
  "exportArchive",
  "Exporting for App Store Distribution",
  "Provisioning profile",
  "doesn't include",
  "entitlement",
  "com.apple.security.application-groups",
  "group.com.acianfrocco.FitLog.shared",
  "Code Signing Error",
  "NSLocalizedDescription",
  "NSLocalizedRecoverySuggestion",
];

export const EXPORT_ERROR_PATTERNS = [
  "IDEDistribution",
  ...HIGH_SIGNAL_EXPORT_PATTERNS,
  "error:",
];

export const EXTENSION_TARGETS = [
  {
    identifier: LIVE_ACTIVITY_IDENTIFIER,
    name: "Carbide Live Activity",
    platform: "IOS",
  },
  {
    identifier: WIDGETS_IDENTIFIER,
    name: "Carbide Widgets",
    platform: "IOS",
  },
];

export const INSPECT_IDENTIFIERS = [
  APP_BUNDLE_IDENTIFIER,
  LIVE_ACTIVITY_IDENTIFIER,
  WIDGETS_IDENTIFIER,
];

export const PORTAL_APP_GROUP_NOTE =
  "Apple's App Store Connect API v1 enables the APP_GROUPS capability toggle on a Bundle ID, while associating the specific App Group container (group.com.acianfrocco.FitLog.shared) to com.acianfrocco.FitLog.Widgets (if not already linked) requires selecting group.com.acianfrocco.FitLog.shared in Apple Developer Portal → Certificates, Identifiers & Profiles → Identifiers → com.acianfrocco.FitLog.Widgets → App Groups → Configure.";

export const ADMIN_BUNDLE_ID_HINT =
  "The ASC API key needs the Admin role to create Bundle IDs, or create the identifier manually in Apple Developer Portal.";

export const ADMIN_CAPABILITY_HINT =
  "The ASC API key needs the Admin role to enable Bundle ID capabilities, or enable APP_GROUPS manually in Apple Developer Portal.";

/** Default true so a local run without the flag cannot mutate App Store Connect. */
export function parseDryRun(value, { defaultValue = true } = {}) {
  return parseBooleanFlag(value, { name: "dry_run", defaultValue });
}

/** Default true: LOG_BUNDLE download is a read-only GET and runs in dry-run too. */
export function parseDownloadLogBundle(value, { defaultValue = true } = {}) {
  return parseBooleanFlag(value, { name: "download_log_bundle", defaultValue });
}

export function parseBooleanFlag(value, { name, defaultValue = true } = {}) {
  if (value == null || String(value).trim() === "") return defaultValue;
  const text = String(value).trim().toLowerCase();
  if (text === "1" || text === "true" || text === "yes") return true;
  if (text === "0" || text === "false" || text === "no") return false;
  throw new Error(`${name} must be true or false (got ${JSON.stringify(String(value))}).`);
}

export function readOptions(env = {}) {
  const dryRun = parseDryRun(
    env.ASC_PROVISION_DRY_RUN ?? env.DRY_RUN,
    { defaultValue: true }
  );
  const downloadLogBundle = parseDownloadLogBundle(
    env.ASC_PROVISION_DOWNLOAD_LOG_BUNDLE ?? env.DOWNLOAD_LOG_BUNDLE,
    { defaultValue: true }
  );
  const rawId = env.CI_BUILD_ACTION_ID;
  const ciBuildActionId = rawId == null ? DEFAULT_CI_BUILD_ACTION_ID : String(rawId).trim();
  return { dryRun, ciBuildActionId, downloadLogBundle };
}

function firstNonEmpty(env, names) {
  for (const name of names) {
    const value = env?.[name];
    if (value != null && String(value).trim()) return String(value).trim();
  }
  return "";
}

/**
 * Match asc-release.yml: prefer APP_STORE_CONNECT_* and fall back to ASC_*.
 * Never returns the secret values in error messages.
 */
export function readAscCredentials(env = {}) {
  const issuerId = firstNonEmpty(env, [
    "APP_STORE_CONNECT_ISSUER_ID",
    "ASC_ISSUER_ID",
  ]);
  const keyId = firstNonEmpty(env, [
    "APP_STORE_CONNECT_KEY_ID",
    "ASC_KEY_ID",
  ]);
  const privateKey = firstNonEmpty(env, [
    "APP_STORE_CONNECT_PRIVATE_KEY",
    "ASC_PRIVATE_KEY",
  ]);
  const missing = [];
  if (!issuerId) missing.push("APP_STORE_CONNECT_ISSUER_ID (or ASC_ISSUER_ID)");
  if (!keyId) missing.push("APP_STORE_CONNECT_KEY_ID (or ASC_KEY_ID)");
  if (!privateKey) missing.push("APP_STORE_CONNECT_PRIVATE_KEY (or ASC_PRIVATE_KEY)");
  if (missing.length > 0) {
    throw new Error(`Missing required env var: ${missing.join(", ")}`);
  }
  return { issuerId, keyId, privateKey };
}

export function normalizeBundleId(resource) {
  const attributes = resource?.attributes || {};
  return {
    id: resource?.id || "",
    identifier: attributes.identifier || "",
    name: attributes.name || "",
    platform: attributes.platform || "",
    seedId: attributes.seedId || "",
  };
}

export function findBundleId(bundleIds, identifier) {
  const list = Array.isArray(bundleIds) ? bundleIds : [];
  return list.find((item) => item.identifier === identifier) || null;
}

export function bundleIdCreatePayload(target) {
  return {
    data: {
      type: "bundleIds",
      attributes: {
        identifier: target.identifier,
        name: target.name,
        platform: target.platform || "IOS",
      },
    },
  };
}

export function capabilityCreatePayload(bundleIdResourceId, capabilityType = "APP_GROUPS") {
  return {
    data: {
      type: "bundleIdCapabilities",
      attributes: { capabilityType },
      relationships: {
        bundleId: {
          data: { type: "bundleIds", id: bundleIdResourceId },
        },
      },
    },
  };
}

export function normalizeCapability(resource) {
  const attributes = resource?.attributes || {};
  return {
    id: resource?.id || "",
    capabilityType: attributes.capabilityType || "",
    settings: attributes.settings ?? null,
  };
}

export function hasCapability(capabilities, capabilityType) {
  const list = Array.isArray(capabilities) ? capabilities : [];
  return list.some((item) => {
    const type = item?.capabilityType || item?.attributes?.capabilityType;
    return type === capabilityType;
  });
}

export function formatPlan(method, path, payload) {
  const lines = [`PLAN: ${method} ${path}`];
  if (payload !== undefined) {
    lines.push(JSON.stringify(payload, null, 2));
  }
  return lines.join("\n");
}

export function formatCallError({ status, method, path, detail }) {
  const statusText = status == null ? "HTTP ?" : `HTTP ${status}`;
  const methodText = method || "GET";
  const pathText = path || "";
  const detailText = detail ? String(detail) : "empty error body";
  return `${statusText} ${methodText} ${pathText}: ${detailText}`.trim();
}

export function permissionHint(status, { mutation = null } = {}) {
  if (status !== 403) return null;
  if (mutation === "bundleIds") return ADMIN_BUNDLE_ID_HINT;
  if (mutation === "bundleIdCapabilities") return ADMIN_CAPABILITY_HINT;
  return "The ASC API key was forbidden for this App Store Connect endpoint. Confirm the key role and app access.";
}

/**
 * Dry-run / apply plan for the two extension Bundle IDs and Widgets APP_GROUPS.
 * widgetsCapabilities is the capability list for Widgets, or null when unknown.
 */
export function planProvisioning({
  bundleIds = [],
  widgetsCapabilities = null,
  dryRun = true,
} = {}) {
  const inspected = {};
  for (const identifier of INSPECT_IDENTIFIERS) {
    inspected[identifier] = findBundleId(bundleIds, identifier);
  }

  const missing = [];
  const present = [];
  for (const target of EXTENSION_TARGETS) {
    const existing = inspected[target.identifier];
    if (existing) present.push({ ...target, resource: existing });
    else missing.push(target);
  }

  const mutations = [];
  for (const target of missing) {
    const payload = bundleIdCreatePayload(target);
    mutations.push({
      method: "POST",
      path: "/v1/bundleIds",
      purpose: `Register ${target.identifier}`,
      payload,
      planText: formatPlan("POST", "/v1/bundleIds", payload),
    });
  }

  const widgets = inspected[WIDGETS_IDENTIFIER];
  const widgetsHasAppGroups = widgetsCapabilities == null
    ? null
    : hasCapability(widgetsCapabilities, "APP_GROUPS");
  const widgetsId = widgets?.id || "{widgets-bundle-id}";
  const needsAppGroups = widgetsHasAppGroups !== true;

  if (needsAppGroups) {
    const payload = capabilityCreatePayload(widgetsId, "APP_GROUPS");
    mutations.push({
      method: "POST",
      path: "/v1/bundleIdCapabilities",
      purpose: `Enable APP_GROUPS on ${WIDGETS_IDENTIFIER}`,
      payload,
      planText: formatPlan("POST", "/v1/bundleIdCapabilities", payload),
    });
  }

  return {
    dryRun: Boolean(dryRun),
    inspected,
    missing,
    present,
    widgetsHasAppGroups,
    needsAppGroups,
    mutations,
    noop: mutations.length === 0,
  };
}

export function formatBuildAction(resource) {
  const attributes = resource?.attributes || {};
  const issueCounts = attributes.issueCounts || {};
  return [
    `ciBuildAction ${resource?.id || "(unknown id)"}`,
    `  name=${attributes.name || "?"}`,
    `  actionType=${attributes.actionType || "?"}`,
    `  executionProgress=${attributes.executionProgress || "?"}`,
    `  completionStatus=${attributes.completionStatus || "?"}`,
    `  issueCounts=${JSON.stringify({
      errors: issueCounts.errors ?? 0,
      warnings: issueCounts.warnings ?? 0,
      analyzerWarnings: issueCounts.analyzerWarnings ?? 0,
      testFailures: issueCounts.testFailures ?? 0,
    })}`,
  ].join("\n");
}

function formatFileSource(fileSource) {
  if (!fileSource) return "(none)";
  if (typeof fileSource === "string") return fileSource;
  const path = fileSource.path || "";
  const line = fileSource.lineNumber;
  if (path && line != null) return `${path}:${line}`;
  return path || JSON.stringify(fileSource);
}

export function formatIssues(issues = []) {
  const list = Array.isArray(issues) ? issues : [];
  const lines = [`Xcode Cloud issues (${list.length}):`];
  if (list.length === 0) {
    lines.push("  (none)");
    return lines.join("\n");
  }
  for (const issue of list) {
    const attributes = issue?.attributes || issue || {};
    lines.push(
      `  issueType=${attributes.issueType || "?"} category=${attributes.category ?? "null"} message=${attributes.message || ""} fileSource=${formatFileSource(attributes.fileSource)}`
    );
  }
  return lines.join("\n");
}

export function artifactAttributes(artifact) {
  return artifact?.attributes || artifact || {};
}

export function artifactDownloadUrl(artifact) {
  const url = artifactAttributes(artifact).downloadUrl;
  return typeof url === "string" && url.trim() ? url.trim() : "";
}

export function artifactFileName(artifact) {
  const attributes = artifactAttributes(artifact);
  return attributes.fileName || attributes.name || artifact?.id || "";
}

export function artifactFileType(artifact) {
  return artifactAttributes(artifact).fileType || "";
}

export function artifactFileSize(artifact) {
  const size = artifactAttributes(artifact).fileSize;
  return size == null || size === "" ? null : size;
}

/**
 * True when a filename looks like a log artifact. Token matching avoids
 * treating product names such as FitLog.ipa as logs.
 */
export function fileNameLooksLikeLog(fileName) {
  const lower = String(fileName || "").toLowerCase();
  if (!lower) return false;
  if (lower.includes("log-bundle") || lower.includes("log_bundle") || lower.includes("logbundle")) {
    return true;
  }
  if (lower.endsWith(".log") || lower.includes(".log.")) return true;
  return /(^|[^a-z0-9])logs?([^a-z0-9]|$)/.test(lower);
}

/**
 * Prefer an exact LOG_BUNDLE with a download URL. Fall back to a filename
 * containing "log" only when no usable LOG_BUNDLE is present.
 */
export function selectLogBundleArtifact(artifacts = []) {
  const list = Array.isArray(artifacts) ? artifacts : [];
  const withUrl = list.filter((item) => artifactDownloadUrl(item));
  const exact = withUrl.find((item) => artifactFileType(item) === "LOG_BUNDLE");
  if (exact) return exact;
  return withUrl.find((item) => fileNameLooksLikeLog(artifactFileName(item))) || null;
}

export function lineMatchesExportError(line) {
  const text = String(line ?? "");
  const lower = text.toLowerCase();
  return EXPORT_ERROR_PATTERNS.some((pattern) => lower.includes(pattern.toLowerCase()));
}

export function logFileScanRank(relativePath) {
  const base = String(relativePath || "").split(/[/\\]/).pop() || "";
  const lower = base.toLowerCase();
  if (/^idedistribution/i.test(base)) return 0;
  if (lower.includes("export")) return 1;
  if (lower.includes("xcodebuild")) return 2;
  if (lower.endsWith(".log") || lower.endsWith(".txt")) return 3;
  if (fileNameLooksLikeLog(base)) return 3;
  return 99;
}

export function shouldScanLogFile(relativePath) {
  return logFileScanRank(relativePath) < 99;
}

function mergeRanges(ranges, maxBlockLines = LOG_BUNDLE_MAX_BLOCK_LINES) {
  if (ranges.length === 0) return [];
  const sorted = [...ranges].sort((a, b) => a.start - b.start || a.end - b.end);
  const merged = [{ ...sorted[0] }];
  for (let i = 1; i < sorted.length; i += 1) {
    const current = sorted[i];
    const last = merged[merged.length - 1];
    const mergedEnd = Math.max(last.end, current.end);
    const mergedLength = mergedEnd - last.start + 1;
    if (current.start <= last.end + 1 && mergedLength <= maxBlockLines) {
      last.end = mergedEnd;
    } else {
      merged.push({ ...current });
    }
  }
  return merged;
}

function splitOversizedRanges(ranges, maxBlockLines = LOG_BUNDLE_MAX_BLOCK_LINES) {
  const split = [];
  for (const range of ranges) {
    for (let start = range.start; start <= range.end; start += maxBlockLines) {
      split.push({
        start,
        end: Math.min(range.end, start + maxBlockLines - 1),
      });
    }
  }
  return split;
}

function lineIncludesPattern(line, pattern) {
  return String(line ?? "").toLowerCase().includes(String(pattern).toLowerCase());
}

export function exportErrorPriority(line) {
  if (HIGH_SIGNAL_EXPORT_PATTERNS.some((pattern) => lineIncludesPattern(line, pattern))) {
    return 0;
  }
  if (lineIncludesPattern(line, "error:")) return 1;
  if (lineIncludesPattern(line, "IDEDistribution")) return 2;
  return 3;
}

export function blockExportErrorPriority(block) {
  const lines = Array.isArray(block?.lines) ? block.lines : [];
  if (lines.length === 0) return 3;
  return Math.min(...lines.map((item) => exportErrorPriority(item?.text ?? item)));
}

/**
 * Collect export-error blocks from one log file, with surrounding context.
 * Overlapping windows are merged so the same lines are not printed twice,
 * but merged blocks stay small so a noisy IDEDistribution log cannot hide
 * the export failure at the end of the file.
 */
export function collectExportErrorBlocks(text, {
  relativePath = "",
  contextLines = LOG_BUNDLE_CONTEXT_LINES,
  maxBlockLines = LOG_BUNDLE_MAX_BLOCK_LINES,
} = {}) {
  const lines = String(text ?? "").split(/\r?\n/);
  const ranges = [];
  for (let i = 0; i < lines.length; i += 1) {
    if (!lineMatchesExportError(lines[i])) continue;
    ranges.push({
      start: Math.max(0, i - contextLines),
      end: Math.min(lines.length - 1, i + contextLines),
    });
  }
  return splitOversizedRanges(mergeRanges(ranges, maxBlockLines), maxBlockLines).map((range) => {
    const blockLines = [];
    for (let i = range.start; i <= range.end; i += 1) {
      blockLines.push({ lineNumber: i + 1, text: lines[i] });
    }
    const block = {
      relativePath,
      startLine: range.start + 1,
      endLine: range.end + 1,
      lines: blockLines,
      fingerprint: `${relativePath}:${range.start + 1}-${range.end + 1}:${blockLines.map((item) => item.text).join("\n")}`,
    };
    block.priority = blockExportErrorPriority(block);
    return block;
  }).sort((a, b) => a.priority - b.priority || b.endLine - a.endLine);
}

function selectFittingBlockLines(block, remaining) {
  const lines = Array.isArray(block?.lines) ? block.lines : [];
  if (remaining <= 0 || lines.length === 0) return [];
  if (lines.length <= remaining) return lines;

  let bestIndex = 0;
  let bestPriority = 99;
  for (let i = 0; i < lines.length; i += 1) {
    const priority = exportErrorPriority(lines[i]?.text ?? lines[i]);
    if (priority < bestPriority) {
      bestPriority = priority;
      bestIndex = i;
    }
  }

  let start = Math.max(0, bestIndex - Math.floor((remaining - 1) / 2));
  if (start + remaining > lines.length) {
    start = Math.max(0, lines.length - remaining);
  }
  return lines.slice(start, start + remaining);
}

export function formatLogBundleInspection({
  artifact = null,
  downloadedBytes = null,
  matchingFiles = [],
  blocks = [],
  error = null,
  skippedReason = null,
  maxOutputLines = LOG_BUNDLE_MAX_OUTPUT_LINES,
} = {}) {
  const lines = ["=== LOG_BUNDLE inspection ==="];
  if (skippedReason) {
    lines.push(skippedReason);
    return lines.join("\n");
  }
  if (error) {
    lines.push(`LOG_BUNDLE inspection failed: ${error}`);
    return lines.join("\n");
  }
  if (!artifact) {
    lines.push("LOG_BUNDLE inspection failed: no LOG_BUNDLE artifact with a downloadUrl was found.");
    return lines.join("\n");
  }

  const fileName = artifactFileName(artifact) || "(unnamed)";
  const fileType = artifactFileType(artifact) || "?";
  const listedSize = artifactFileSize(artifact);
  const sizeText = downloadedBytes == null
    ? (listedSize == null ? "?" : String(listedSize))
    : String(downloadedBytes);
  lines.push(`Downloaded: ${fileName} fileType=${fileType} size=${sizeText} bytes`);

  lines.push("Matching log files:");
  if (!matchingFiles.length) {
    lines.push("  (none)");
  } else {
    for (const file of matchingFiles) lines.push(`  - ${file}`);
  }

  lines.push("Matched export error blocks:");
  if (!blocks.length) {
    lines.push("  (none)");
    return lines.join("\n");
  }

  let printed = 0;
  let truncated = false;
  const seen = new Set();
  for (const block of blocks) {
    if (seen.has(block.fingerprint)) continue;
    seen.add(block.fingerprint);
    const header = `  --- ${block.relativePath || "(log)"}:${block.startLine}-${block.endLine} ---`;
    if (printed + 1 > maxOutputLines) {
      truncated = true;
      break;
    }
    lines.push(header);
    printed += 1;
    const remaining = maxOutputLines - printed;
    if (remaining <= 0) {
      truncated = true;
      break;
    }
    const blockLines = selectFittingBlockLines(block, remaining);
    if (blockLines.length < block.lines.length) truncated = true;
    for (const item of blockLines) {
      if (printed >= maxOutputLines) {
        truncated = true;
        break;
      }
      lines.push(`  ${item.lineNumber}| ${item.text}`);
      printed += 1;
    }
  }
  if (truncated) {
    lines.push(`  (truncated at ${maxOutputLines} lines)`);
  }
  return lines.join("\n");
}

export function formatArtifacts(artifacts = []) {
  const list = Array.isArray(artifacts) ? artifacts : [];
  const lines = [`Xcode Cloud artifacts (${list.length}):`];
  if (list.length === 0) {
    lines.push("  (none)");
    return lines.join("\n");
  }
  for (const artifact of list) {
    const attributes = artifact?.attributes || artifact || {};
    const name = attributes.fileName || attributes.name || artifact?.id || "?";
    const fileType = attributes.fileType || "?";
    const fileSize = attributes.fileSize ?? "?";
    lines.push(`  name=${name} fileType=${fileType} fileSize=${fileSize}`);
  }
  return lines.join("\n");
}

export function formatCapabilityList(identifier, capabilities) {
  const list = Array.isArray(capabilities) ? capabilities : [];
  const types = list
    .map((item) => item.capabilityType || item?.attributes?.capabilityType)
    .filter(Boolean);
  if (types.length === 0) {
    return `${identifier} capabilities: (none)`;
  }
  return `${identifier} capabilities: ${types.join(", ")}`;
}

export function buildSummary({
  dryRun = true,
  succeeded = [],
  permissionGaps = [],
  errors = [],
  remainingPortalNote = PORTAL_APP_GROUP_NOTE,
} = {}) {
  const lines = [
    "=== Summary ===",
    `dry_run=${dryRun ? "true" : "false"}`,
    "",
    "Succeeded automatically via ASC API:",
  ];
  if (succeeded.length === 0) {
    lines.push("  (none)");
  } else {
    for (const item of succeeded) lines.push(`  - ${item}`);
  }
  lines.push("", "HTTP 403 permission gaps:");
  if (permissionGaps.length === 0) {
    lines.push("  (none)");
  } else {
    for (const item of permissionGaps) lines.push(`  - ${item}`);
  }
  if (errors.length > 0) {
    lines.push("", "Other API errors:");
    for (const item of errors) lines.push(`  - ${item}`);
  }
  lines.push("", "Remaining 1-click portal note:", `  ${remainingPortalNote}`);
  return lines.join("\n");
}
