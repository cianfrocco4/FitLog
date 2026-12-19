/**
 * Pure planning and formatting for extension Bundle ID provisioning.
 * No network and no secrets. scripts/asc-provision/run.mjs performs the reads/writes.
 */

export const APP_BUNDLE_IDENTIFIER = "com.acianfrocco.FitLog";
export const LIVE_ACTIVITY_IDENTIFIER = "com.acianfrocco.FitLog.LiveActivity";
export const WIDGETS_IDENTIFIER = "com.acianfrocco.FitLog.Widgets";
export const SHARED_APP_GROUP = "group.com.acianfrocco.FitLog.shared";
export const DEFAULT_CI_BUILD_ACTION_ID = "44a932d8-bf49-4fcf-8f4c-4eb6e9a6ee48";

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
  if (value == null || String(value).trim() === "") return defaultValue;
  const text = String(value).trim().toLowerCase();
  if (text === "1" || text === "true" || text === "yes") return true;
  if (text === "0" || text === "false" || text === "no") return false;
  throw new Error(`dry_run must be true or false (got ${JSON.stringify(String(value))}).`);
}

export function readOptions(env = {}) {
  const dryRun = parseDryRun(
    env.ASC_PROVISION_DRY_RUN ?? env.DRY_RUN,
    { defaultValue: true }
  );
  const rawId = env.CI_BUILD_ACTION_ID;
  const ciBuildActionId = rawId == null ? DEFAULT_CI_BUILD_ACTION_ID : String(rawId).trim();
  return { dryRun, ciBuildActionId };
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
