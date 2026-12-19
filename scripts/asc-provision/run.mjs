#!/usr/bin/env node
/**
 * Diagnose an Xcode Cloud build action and provision FitLog extension Bundle IDs.
 *
 * Reuses JWT signing and the ASC HTTP client from scripts/asc/.
 *
 * Required env (APP_STORE_CONNECT_* preferred, ASC_* fallback):
 *   APP_STORE_CONNECT_ISSUER_ID or ASC_ISSUER_ID
 *   APP_STORE_CONNECT_KEY_ID or ASC_KEY_ID
 *   APP_STORE_CONNECT_PRIVATE_KEY or ASC_PRIVATE_KEY
 * Optional env:
 *   ASC_PROVISION_DRY_RUN  (default true; 1/true = reads only)
 *   CI_BUILD_ACTION_ID     (blank skips Xcode Cloud diagnostics)
 *   ASC_PROVISION_DOWNLOAD_LOG_BUNDLE  (default true; read-only GET)
 *
 * Never prints secrets or private keys.
 */

import { ascGetAll, ascRequest, AscApiError, formatAscError } from "../asc/client.mjs";
import { makeAscToken } from "../asc/jwt.mjs";
import { inspectLogBundle } from "./log-bundle.mjs";
import {
  APP_BUNDLE_IDENTIFIER,
  LIVE_ACTIVITY_IDENTIFIER,
  WIDGETS_IDENTIFIER,
  buildSummary,
  capabilityCreatePayload,
  findBundleId,
  formatArtifacts,
  formatBuildAction,
  formatCallError,
  formatCapabilityList,
  formatIssues,
  normalizeBundleId,
  normalizeCapability,
  permissionHint,
  planProvisioning,
  readAscCredentials,
  readOptions,
} from "./logic.mjs";

const MUTATING_METHODS = new Set(["POST", "PATCH", "DELETE"]);

function pathForLog(urlOrPath) {
  try {
    if (urlOrPath.startsWith("http://") || urlOrPath.startsWith("https://")) {
      const parsed = new URL(urlOrPath);
      return `${parsed.pathname}${parsed.search}`;
    }
  } catch {
    // Fall through to the raw path.
  }
  return urlOrPath;
}

function recordFailure(report, err, { method, path, mutation = null } = {}) {
  const status = err instanceof AscApiError ? err.status : null;
  const detail = err instanceof AscApiError
    ? formatAscError(err.body)
    : (err?.message || String(err));
  const line = formatCallError({
    status,
    method: err instanceof AscApiError ? err.method : method,
    path: err instanceof AscApiError ? pathForLog(err.url) : path,
    detail,
  });
  console.error(line);
  const hint = permissionHint(status, { mutation });
  if (hint) {
    console.error(hint);
    report.permissionGaps.push(`${line} — ${hint}`);
  } else {
    report.errors.push(line);
  }
  return { ok: false, status, detail, line };
}

async function safeGet(token, path, report) {
  try {
    const body = await ascRequest(token, path);
    return { ok: true, body };
  } catch (err) {
    return recordFailure(report, err, { method: "GET", path });
  }
}

async function safeGetAll(token, path, report, { maxPages = 10 } = {}) {
  try {
    const page = await ascGetAll(token, path, { maxPages });
    return { ok: true, page };
  } catch (err) {
    return recordFailure(report, err, { method: "GET", path });
  }
}

async function mutate(token, path, options, { dryRun, report, mutation }) {
  const method = options.method || "POST";
  if (dryRun) {
    throw new Error(`Refusing ${method} ${path} because dry_run is true.`);
  }
  if (!MUTATING_METHODS.has(method)) {
    throw new Error(`mutate() only allows POST/PATCH/DELETE (got ${method}).`);
  }
  try {
    const body = await ascRequest(token, path, options);
    return { ok: true, body };
  } catch (err) {
    return recordFailure(report, err, { method, path, mutation });
  }
}

async function stepLogBundle(artifacts, options, report) {
  console.log("");
  if (!options.downloadLogBundle) {
    const skipped = await inspectLogBundle(artifacts, { enabled: false });
    console.log(skipped.text);
    report.succeeded.push("Skipped LOG_BUNDLE download (download_log_bundle=false)");
    return;
  }
  const inspection = await inspectLogBundle(artifacts, { enabled: true });
  console.log(inspection.text);
  if (inspection.ok) {
    report.succeeded.push("Inspected Xcode Cloud LOG_BUNDLE export errors");
  } else {
    console.log("Continuing diagnostics after LOG_BUNDLE inspection failure.");
  }
}

async function stepXcodeCloud(token, options, report) {
  const ciBuildActionId = options.ciBuildActionId;
  console.log("=== Step 1 — Xcode Cloud build action diagnostics ===");
  if (!ciBuildActionId) {
    console.log("Skipping Xcode Cloud diagnostics because ci_build_action_id is blank.");
    report.succeeded.push("Skipped Xcode Cloud diagnostics (blank ci_build_action_id)");
    return;
  }

  const encoded = encodeURIComponent(ciBuildActionId);
  const actionPath = `/v1/ciBuildActions/${encoded}`;
  const action = await safeGet(token, actionPath, report);
  if (action.ok) {
    console.log(formatBuildAction(action.body?.data));
    report.succeeded.push(`Read ciBuildAction ${ciBuildActionId}`);
  }

  const issuesPath = `/v1/ciBuildActions/${encoded}/issues?limit=200`;
  const issues = await safeGetAll(token, issuesPath, report);
  if (issues.ok) {
    console.log(formatIssues(issues.page.data));
    if (issues.page.truncated) {
      console.log("  (issue list truncated)");
    }
    report.succeeded.push(`Read ${issues.page.data.length} Xcode Cloud issue(s)`);
  }

  const artifactsPath = `/v1/ciBuildActions/${encoded}/artifacts?limit=200`;
  const artifacts = await safeGetAll(token, artifactsPath, report);
  if (artifacts.ok) {
    console.log(formatArtifacts(artifacts.page.data));
    if (artifacts.page.truncated) {
      console.log("  (artifact list truncated)");
    }
    report.succeeded.push(`Read ${artifacts.page.data.length} Xcode Cloud artifact(s)`);
    await stepLogBundle(artifacts.page.data, options, report);
  } else if (options.downloadLogBundle) {
    console.log("");
    console.log("=== LOG_BUNDLE inspection ===");
    console.log("Skipping LOG_BUNDLE inspection because the artifact list failed.");
  }
}

async function listBundleIds(token, report) {
  const listed = await safeGetAll(token, "/v1/bundleIds?limit=200", report, { maxPages: 10 });
  if (!listed.ok) return { ok: false, bundleIds: [] };
  const bundleIds = listed.page.data.map(normalizeBundleId);
  if (listed.page.truncated) {
    console.log("WARN: bundleIds list was truncated.");
  }
  report.succeeded.push(`Listed ${bundleIds.length} Bundle ID(s)`);
  return { ok: true, bundleIds };
}

async function readCapabilities(token, bundleId, identifier, report) {
  if (!bundleId?.id) {
    console.log(`${identifier} capabilities: skipped (Bundle ID resource is missing)`);
    return { ok: false, capabilities: null };
  }
  const path = `/v1/bundleIds/${encodeURIComponent(bundleId.id)}/bundleIdCapabilities`;
  const listed = await safeGetAll(token, path, report, { maxPages: 5 });
  if (!listed.ok) return { ok: false, capabilities: null };
  const capabilities = listed.page.data.map(normalizeCapability);
  console.log(formatCapabilityList(identifier, capabilities));
  report.succeeded.push(`Read capabilities for ${identifier}`);
  return { ok: true, capabilities };
}

async function stepBundleIds(token, options, report) {
  console.log("");
  console.log("=== Step 2 — Inspect & provision extension Bundle IDs ===");
  const listed = await listBundleIds(token, report);
  let bundleIds = listed.bundleIds;

  for (const identifier of [
    APP_BUNDLE_IDENTIFIER,
    LIVE_ACTIVITY_IDENTIFIER,
    WIDGETS_IDENTIFIER,
  ]) {
    const match = findBundleId(bundleIds, identifier);
    if (match) {
      console.log(
        `FOUND ${identifier} id=${match.id} name=${match.name || "?"} platform=${match.platform || "?"}`
      );
    } else if (listed.ok) {
      console.log(`MISSING ${identifier}`);
    } else {
      console.log(`UNKNOWN ${identifier} (bundleIds list failed)`);
    }
  }

  if (!listed.ok) {
    console.log("Skipping Bundle ID registration because the bundleIds list failed.");
    return { bundleIds, listedOk: false };
  }

  const plan = planProvisioning({
    bundleIds,
    widgetsCapabilities: null,
    dryRun: options.dryRun,
  });

  for (const target of plan.missing) {
    const mutation = plan.mutations.find(
      (item) => item.path === "/v1/bundleIds" && item.payload.data.attributes.identifier === target.identifier
    );
    if (options.dryRun) {
      console.log(mutation.planText);
      report.succeeded.push(`Planned POST /v1/bundleIds for ${target.identifier}`);
      continue;
    }
    const created = await mutate(token, "/v1/bundleIds", {
      method: "POST",
      body: mutation.payload,
    }, { dryRun: options.dryRun, report, mutation: "bundleIds" });
    if (created.ok) {
      const resource = normalizeBundleId(created.body?.data);
      console.log(`CREATED ${resource.identifier || target.identifier} id=${resource.id}`);
      report.succeeded.push(`Registered Bundle ID ${target.identifier}`);
      bundleIds = [...bundleIds, resource.identifier ? resource : { ...resource, identifier: target.identifier }];
    }
  }

  if (plan.missing.length === 0 && listed.ok) {
    report.succeeded.push("Extension Bundle IDs already registered");
  }

  return { bundleIds, listedOk: true };
}

async function stepAppGroups(token, options, listed, report) {
  console.log("");
  console.log("=== Step 3 — Enable APP_GROUPS on com.acianfrocco.FitLog.Widgets ===");
  if (!listed.listedOk) {
    console.log("Skipping APP_GROUPS inspection because the bundleIds list failed.");
    return;
  }
  const bundleIds = listed.bundleIds;
  const appBundle = findBundleId(bundleIds, APP_BUNDLE_IDENTIFIER);
  await readCapabilities(token, appBundle, APP_BUNDLE_IDENTIFIER, report);

  let widgets = findBundleId(bundleIds, WIDGETS_IDENTIFIER);
  let widgetsCapabilities = null;
  if (widgets) {
    const caps = await readCapabilities(token, widgets, WIDGETS_IDENTIFIER, report);
    widgetsCapabilities = caps.capabilities;
  } else {
    console.log(`${WIDGETS_IDENTIFIER} capabilities: skipped (Bundle ID is missing)`);
  }

  const plan = planProvisioning({
    bundleIds,
    widgetsCapabilities: widgets ? widgetsCapabilities : [],
    dryRun: options.dryRun,
  });

  if (!plan.needsAppGroups) {
    console.log(`APP_GROUPS already enabled on ${WIDGETS_IDENTIFIER}`);
    report.succeeded.push(`APP_GROUPS already enabled on ${WIDGETS_IDENTIFIER}`);
    return;
  }

  const mutation = plan.mutations.find((item) => item.path === "/v1/bundleIdCapabilities");
  if (!widgets && options.dryRun) {
    console.log(mutation.planText);
    report.succeeded.push(`Planned POST /v1/bundleIdCapabilities for ${WIDGETS_IDENTIFIER}`);
    return;
  }
  if (!widgets) {
    console.log(
      `Cannot enable APP_GROUPS because ${WIDGETS_IDENTIFIER} is not registered.`
    );
    report.errors.push(`Cannot enable APP_GROUPS because ${WIDGETS_IDENTIFIER} is not registered.`);
    return;
  }
  if (widgetsCapabilities == null) {
    console.log(
      `Cannot confirm APP_GROUPS on ${WIDGETS_IDENTIFIER} because the capability list failed.`
    );
    return;
  }

  const payload = capabilityCreatePayload(widgets.id, "APP_GROUPS");
  if (options.dryRun) {
    console.log(mutation.planText);
    report.succeeded.push(`Planned POST /v1/bundleIdCapabilities for ${WIDGETS_IDENTIFIER}`);
    return;
  }

  const enabled = await mutate(token, "/v1/bundleIdCapabilities", {
    method: "POST",
    body: payload,
  }, { dryRun: options.dryRun, report, mutation: "bundleIdCapabilities" });
  if (enabled.ok) {
    console.log(`ENABLED APP_GROUPS on ${WIDGETS_IDENTIFIER}`);
    report.succeeded.push(`Enabled APP_GROUPS on ${WIDGETS_IDENTIFIER}`);
  }
}

async function main() {
  const options = readOptions(process.env);
  console.log(`dry_run=${options.dryRun ? "true" : "false"}`);
  console.log(
    options.ciBuildActionId
      ? `ci_build_action_id=${options.ciBuildActionId}`
      : "ci_build_action_id=(blank; skip Xcode Cloud diagnostics)"
  );
  console.log(`download_log_bundle=${options.downloadLogBundle ? "true" : "false"}`);

  const { issuerId, keyId, privateKey } = readAscCredentials(process.env);
  const token = makeAscToken({ issuerId, keyId, privateKeyPem: privateKey });

  const report = {
    succeeded: [],
    permissionGaps: [],
    errors: [],
  };

  await stepXcodeCloud(token, options, report);
  const listed = await stepBundleIds(token, options, report);
  await stepAppGroups(token, options, listed, report);

  console.log("");
  console.log(buildSummary({
    dryRun: options.dryRun,
    succeeded: report.succeeded,
    permissionGaps: report.permissionGaps,
    errors: report.errors,
  }));

  if (report.permissionGaps.length > 0 || report.errors.length > 0) {
    process.exitCode = 1;
  }
}

main().catch((err) => {
  const message = err?.message || String(err);
  console.error(message);
  if (err?.stack && process.env.ASC_DEBUG === "1") console.error(err.stack);
  process.exit(1);
});
