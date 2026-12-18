#!/usr/bin/env node
/**
 * Check, submit, or release an iOS App Store version.
 *
 * Xcode Cloud uploads the signed build. This script only talks to the
 * App Store Connect API. It does not upload a binary.
 *
 *   ASC_ACTION=check node scripts/asc-release/run.mjs
 *   ASC_ACTION=submit ASC_DRY_RUN=1 node scripts/asc-release/run.mjs
 *   ASC_ACTION=submit ASC_DRY_RUN=0 node scripts/asc-release/run.mjs
 *   ASC_ACTION=release ASC_DRY_RUN=0 node scripts/asc-release/run.mjs
 *
 * Required env: APP_STORE_CONNECT_ISSUER_ID, APP_STORE_CONNECT_KEY_ID,
 * APP_STORE_CONNECT_PRIVATE_KEY, APP_STORE_CONNECT_APP_ID.
 * The API key role must be App Manager or Admin.
 */

import fs from "node:fs";

import { ascGetAll, ascRequest, AscApiError } from "../asc/client.mjs";
import { makeAscToken } from "../asc/jwt.mjs";
import {
  buildCheckReport,
  formatCheckReport,
  EDITABLE_STATES,
  normalizeApp,
  normalizeBuilds,
  normalizeReviewSubmission,
  normalizeVersions,
  planRelease,
  planSubmit,
  readOptions,
  selectBuild,
} from "./logic.mjs";

function required(name) {
  const value = process.env[name];
  if (!value || !value.trim()) {
    throw new Error(`Missing required env var: ${name}`);
  }
  return value.trim();
}

function applyArgv(argv) {
  const action = argv[2];
  if (action && !action.startsWith("-") && !process.env.ASC_ACTION) {
    process.env.ASC_ACTION = action;
  }
  if (argv.includes("--dry-run")) {
    process.env.ASC_DRY_RUN = "1";
  }
}

function explainFailure(err) {
  const message = err?.message || String(err);
  if (err instanceof AscApiError && err.status === 401) {
    return `${message}\nThe issuer id, key id, or private key was rejected. Confirm the .p8 matches APP_STORE_CONNECT_KEY_ID.`;
  }
  if (err instanceof AscApiError && err.status === 403) {
    return `${message}\nThe API key role must be App Manager or Admin, and the key must be allowed to access this app.`;
  }
  return message;
}

function printResult(result) {
  for (const warning of result.warnings || []) {
    console.log(`WARN: ${warning}`);
  }
  console.log(JSON.stringify(result, null, 2));
}

function failResult(result) {
  for (const warning of result.warnings || []) {
    console.error(`WARN: ${warning}`);
  }
  for (const error of result.errors || []) {
    console.error(error);
  }
  process.exitCode = 1;
}

async function loadCredentials() {
  const issuerId = required("APP_STORE_CONNECT_ISSUER_ID");
  const keyId = required("APP_STORE_CONNECT_KEY_ID");
  const privateKey = required("APP_STORE_CONNECT_PRIVATE_KEY");
  const appId = required("APP_STORE_CONNECT_APP_ID");
  const token = makeAscToken({ issuerId, keyId, privateKeyPem: privateKey });
  return { appId, token };
}

async function fetchApp(token, appId) {
  const body = await ascRequest(token, `/v1/apps/${encodeURIComponent(appId)}`);
  if (!body?.data?.id) {
    throw new Error(`App Store Connect did not return app ${appId}.`);
  }
  return normalizeApp(body.data);
}

async function fetchBuilds(token, appId, buildNumber) {
  const params = new URLSearchParams({
    "filter[app]": appId,
    sort: "-uploadedDate",
    limit: "50",
    include: "preReleaseVersion",
  });
  if (buildNumber) params.set("filter[version]", buildNumber);
  return ascGetAll(token, `/v1/builds?${params}`, { maxPages: 4 });
}

async function fetchVersions(token, appId) {
  const params = new URLSearchParams({
    "filter[platform]": "IOS",
    limit: "200",
    include: "build",
  });
  return ascGetAll(
    token,
    `/v1/apps/${encodeURIComponent(appId)}/appStoreVersions?${params}`,
    { maxPages: 2 }
  );
}

async function readWhatsNew(token, versionId, locale) {
  const body = await ascRequest(
    token,
    `/v1/appStoreVersions/${encodeURIComponent(versionId)}/appStoreVersionLocalizations?limit=200`
  );
  const localizations = body?.data || [];
  const match = localizations.find((item) => item.attributes?.locale === locale)
    || localizations.find((item) => item.attributes?.locale?.toLowerCase() === locale.toLowerCase());
  const text = match?.attributes?.whatsNew;
  return text && String(text).trim() ? String(text).trim() : null;
}

async function readOpenSubmissions(token, appId) {
  const params = new URLSearchParams({
    "filter[app]": appId,
    "filter[state]": "READY_FOR_REVIEW",
    limit: "10",
  });
  const page = await ascGetAll(token, `/v1/reviewSubmissions?${params}`, { maxPages: 1 });
  const submissions = [];
  for (const resource of page.data) {
    const items = await ascRequest(
      token,
      `/v1/reviewSubmissions/${encodeURIComponent(resource.id)}/items?limit=50`
    );
    submissions.push(normalizeReviewSubmission(resource, items?.data || []));
  }
  return submissions;
}

function readMetadata(metadataPath) {
  try {
    return { markdown: fs.readFileSync(metadataPath, "utf8"), error: null };
  } catch (err) {
    if (err && err.code === "ENOENT") {
      return { markdown: null, error: `Metadata file not found at ${metadataPath}` };
    }
    throw err;
  }
}

async function commandCheck(token, appId) {
  const app = await fetchApp(token, appId);
  const [buildsPage, versionsPage] = await Promise.all([
    fetchBuilds(token, appId, null),
    fetchVersions(token, appId),
  ]);
  const report = buildCheckReport({
    app,
    builds: normalizeBuilds(buildsPage.data, buildsPage.included),
    versions: normalizeVersions(versionsPage.data),
    buildsTruncated: buildsPage.truncated,
    versionsTruncated: versionsPage.truncated,
  });
  console.log(formatCheckReport(report));
  console.log("");
  console.log(JSON.stringify(report, null, 2));
}

async function gatherSubmitContext(token, appId, options) {
  const [buildsPage, versionsPage] = await Promise.all([
    fetchBuilds(token, appId, options.buildNumber),
    fetchVersions(token, appId),
  ]);
  const builds = normalizeBuilds(buildsPage.data, buildsPage.included);
  const versions = normalizeVersions(versionsPage.data);
  const metadata = options.whatsNew ? { markdown: null, error: null } : readMetadata(options.metadataPath);

  let existingWhatsNew = null;
  let openReviewSubmissions = [];
  const selected = selectBuild(builds, {
    buildNumber: options.buildNumber,
    marketingVersion: options.version,
  });
  if (selected.ok) {
    const targetVersion = options.version || selected.build.marketingVersion;
    const notesVersion = versions.find((version) => (
      version.versionString === targetVersion
      && (!version.platform || version.platform === "IOS")
      && (EDITABLE_STATES.has(version.state) || version.state === "READY_FOR_REVIEW")
    ));
    if (notesVersion) {
      existingWhatsNew = await readWhatsNew(token, notesVersion.id, options.locale);
    }
    openReviewSubmissions = await readOpenSubmissions(token, appId);
  }

  return {
    builds,
    versions,
    buildsTruncated: buildsPage.truncated,
    versionsTruncated: versionsPage.truncated,
    metadataMarkdown: metadata.markdown,
    metadataReadError: metadata.error,
    existingWhatsNew,
    openReviewSubmissions,
  };
}

async function createReviewSubmission(token, appId) {
  const withPlatform = {
    data: {
      type: "reviewSubmissions",
      attributes: { platform: "IOS" },
      relationships: {
        app: { data: { type: "apps", id: appId } },
      },
    },
  };
  try {
    return await ascRequest(token, "/v1/reviewSubmissions", { method: "POST", body: withPlatform });
  } catch (err) {
    if (err instanceof AscApiError && err.status === 400 && /platform/i.test(err.message)) {
      const withoutPlatform = {
        data: {
          type: "reviewSubmissions",
          relationships: withPlatform.data.relationships,
        },
      };
      return ascRequest(token, "/v1/reviewSubmissions", { method: "POST", body: withoutPlatform });
    }
    throw err;
  }
}

async function ensureReviewSubmission(token, appId, review) {
  if (review.action === "reuse" && review.id) return review.id;
  try {
    const created = await createReviewSubmission(token, appId);
    const id = created?.data?.id;
    if (!id) throw new Error("App Store Connect did not return a review submission id.");
    return id;
  } catch (err) {
    if (!(err instanceof AscApiError) || err.status !== 409) throw err;
    const open = await readOpenSubmissions(token, appId);
    const ready = open.filter((submission) => submission.state === "READY_FOR_REVIEW" && (!submission.platform || submission.platform === "IOS"));
    if (ready.length === 1 && ready[0].appStoreVersionIds.length === 0 && ready[0].otherItemCount === 0) {
      return ready[0].id;
    }
    throw err;
  }
}

async function addVersionItem(token, submissionId, versionId) {
  try {
    await ascRequest(token, "/v1/reviewSubmissionItems", {
      method: "POST",
      body: {
        data: {
          type: "reviewSubmissionItems",
          relationships: {
            reviewSubmission: { data: { type: "reviewSubmissions", id: submissionId } },
            appStoreVersion: { data: { type: "appStoreVersions", id: versionId } },
          },
        },
      },
    });
  } catch (err) {
    if (err instanceof AscApiError && err.status === 409) {
      console.log(`review submission item for version ${versionId} already exists; continuing`);
      return;
    }
    throw err;
  }
}

async function upsertWhatsNew(token, versionId, locale, text) {
  const body = await ascRequest(
    token,
    `/v1/appStoreVersions/${encodeURIComponent(versionId)}/appStoreVersionLocalizations?limit=200`
  );
  const localizations = body?.data || [];
  const existing = localizations.find((item) => item.attributes?.locale === locale)
    || localizations.find((item) => item.attributes?.locale?.toLowerCase() === locale.toLowerCase());
  if (existing) {
    if ((existing.attributes?.whatsNew || "") === text) {
      return { action: "unchanged", id: existing.id };
    }
    await ascRequest(token, `/v1/appStoreVersionLocalizations/${encodeURIComponent(existing.id)}`, {
      method: "PATCH",
      body: {
        data: {
          type: "appStoreVersionLocalizations",
          id: existing.id,
          attributes: { whatsNew: text },
        },
      },
    });
    return { action: "updated", id: existing.id };
  }
  const created = await ascRequest(token, "/v1/appStoreVersionLocalizations", {
    method: "POST",
    body: {
      data: {
        type: "appStoreVersionLocalizations",
        attributes: { locale, whatsNew: text },
        relationships: {
          appStoreVersion: { data: { type: "appStoreVersions", id: versionId } },
        },
      },
    },
  });
  const id = created?.data?.id;
  if (!id) throw new Error(`App Store Connect did not return a localization id for ${locale}.`);
  return { action: "created", id };
}

async function executeSubmit(token, appId, plan) {
  let versionId = plan.version.id;
  if (plan.version.action === "create") {
    const created = await ascRequest(token, "/v1/appStoreVersions", {
      method: "POST",
      body: {
        data: {
          type: "appStoreVersions",
          attributes: {
            platform: "IOS",
            versionString: plan.marketingVersion,
            releaseType: plan.releaseType,
          },
          relationships: {
            app: { data: { type: "apps", id: appId } },
          },
        },
      },
    });
    versionId = created?.data?.id;
    if (!versionId) throw new Error("App Store Connect did not return a new appStoreVersion id.");
    console.log(`created iOS version ${plan.marketingVersion} (${versionId})`);
  } else if (plan.version.releaseType && plan.version.releaseType !== plan.releaseType && plan.version.action === "reuse") {
    await ascRequest(token, `/v1/appStoreVersions/${encodeURIComponent(versionId)}`, {
      method: "PATCH",
      body: {
        data: {
          type: "appStoreVersions",
          id: versionId,
          attributes: { releaseType: plan.releaseType },
        },
      },
    });
    console.log(`set releaseType ${plan.releaseType} on ${versionId}`);
  }

  const canEdit = plan.version.action === "create" || plan.version.action === "reuse";
  if (canEdit && plan.build.usesNonExemptEncryption == null) {
    await ascRequest(token, `/v1/builds/${encodeURIComponent(plan.build.id)}`, {
      method: "PATCH",
      body: {
        data: {
          type: "builds",
          id: plan.build.id,
          attributes: { usesNonExemptEncryption: false },
        },
      },
    });
    console.log(`set usesNonExemptEncryption=false on build ${plan.build.buildNumber}`);
  }

  let whatsNewResult = null;
  if (canEdit && plan.whatsNew.text && plan.whatsNew.source !== "existing") {
    whatsNewResult = await upsertWhatsNew(token, versionId, plan.locale, plan.whatsNew.text);
    console.log(`${whatsNewResult.action} ${plan.locale} whatsNew (${whatsNewResult.id})`);
  }

  if (plan.version.action === "create" || plan.version.buildId !== plan.build.id) {
    await ascRequest(
      token,
      `/v1/appStoreVersions/${encodeURIComponent(versionId)}/relationships/build`,
      {
        method: "PATCH",
        body: { data: { type: "builds", id: plan.build.id } },
      }
    );
    console.log(`attached build ${plan.build.buildNumber} (${plan.build.id}) to version ${versionId}`);
  }

  const submissionId = await ensureReviewSubmission(token, appId, plan.reviewSubmission);
  if (!plan.reviewSubmission.alreadyIncludesVersion) {
    await addVersionItem(token, submissionId, versionId);
    console.log(`added version ${versionId} to review submission ${submissionId}`);
  }
  const submitted = await ascRequest(token, `/v1/reviewSubmissions/${encodeURIComponent(submissionId)}`, {
    method: "PATCH",
    body: {
      data: {
        type: "reviewSubmissions",
        id: submissionId,
        attributes: { submitted: true },
      },
    },
  });
  const fresh = await ascRequest(token, `/v1/appStoreVersions/${encodeURIComponent(versionId)}`);
  const attributes = fresh?.data?.attributes || {};
  return {
    ok: true,
    action: "submit",
    dryRun: false,
    marketingVersion: plan.marketingVersion,
    releaseType: plan.releaseType,
    buildId: plan.build.id,
    buildNumber: plan.build.buildNumber,
    versionId,
    reviewSubmissionId: submissionId,
    reviewSubmissionState: submitted?.data?.attributes?.state || null,
    appVersionState: attributes.appVersionState || null,
    appStoreState: attributes.appStoreState || null,
    whatsNew: whatsNewResult,
  };
}

async function commandSubmit(token, appId, options) {
  const context = await gatherSubmitContext(token, appId, options);
  const result = planSubmit({
    builds: context.builds,
    versions: context.versions,
    buildNumber: options.buildNumber,
    marketingVersion: options.version,
    releaseType: options.releaseType,
    whatsNewText: options.whatsNew,
    metadataMarkdown: context.metadataMarkdown,
    metadataReadError: context.metadataReadError,
    existingWhatsNew: context.existingWhatsNew,
    openReviewSubmissions: context.openReviewSubmissions,
    locale: options.locale,
    buildsTruncated: context.buildsTruncated,
    versionsTruncated: context.versionsTruncated,
  });
  if (!result.ok) {
    failResult(result);
    return;
  }
  if (options.dryRun || result.plan.action === "already-submitted") {
    printResult({
      ok: true,
      dryRun: options.dryRun,
      wrote: false,
      ...result,
    });
    return;
  }
  const executed = await executeSubmit(token, appId, result.plan);
  printResult({ ...executed, warnings: result.warnings });
}

async function executeRelease(token, plan) {
  const versionId = plan.version.id;
  const response = await ascRequest(token, "/v1/appStoreVersionReleaseRequests", {
    method: "POST",
    body: {
      data: {
        type: "appStoreVersionReleaseRequests",
        attributes: {},
        relationships: {
          appStoreVersion: { data: { type: "appStoreVersions", id: versionId } },
        },
      },
    },
  });
  return {
    ok: true,
    action: "release",
    dryRun: false,
    versionId,
    versionString: plan.version.versionString,
    releaseRequestId: response?.data?.id || null,
  };
}

async function commandRelease(token, appId, options) {
  const versionsPage = await fetchVersions(token, appId);
  const result = planRelease({
    versions: normalizeVersions(versionsPage.data),
    marketingVersion: options.version,
  });
  if (!result.ok) {
    failResult(result);
    return;
  }
  if (options.dryRun || result.plan.action === "noop") {
    printResult({
      ok: true,
      dryRun: options.dryRun,
      wrote: false,
      ...result,
    });
    return;
  }
  const executed = await executeRelease(token, result.plan);
  printResult({ ...executed, warnings: result.warnings });
}

async function main() {
  applyArgv(process.argv);
  const options = readOptions(process.env);
  const { appId, token } = await loadCredentials();
  if (options.action === "check") {
    await commandCheck(token, appId);
    return;
  }
  if (options.action === "submit") {
    await commandSubmit(token, appId, options);
    return;
  }
  await commandRelease(token, appId, options);
}

main().catch((err) => {
  console.error(explainFailure(err));
  if (err?.stack && process.env.ASC_DEBUG === "1") console.error(err.stack);
  process.exit(1);
});
