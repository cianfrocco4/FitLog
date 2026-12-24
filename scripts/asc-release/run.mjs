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
 *   ASC_ACTION=sync ASC_DRY_RUN=1 node scripts/asc-release/run.mjs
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
  APP_INFO_FIELDS,
  VERSION_LOCALIZATION_FIELDS,
  buildCheckReport,
  findLocalization,
  formatCheckReport,
  formatMetadataPlan,
  formatScreenshotPlan,
  EDITABLE_STATES,
  interpretScreenshotDeliveryState,
  localizationAttributes,
  normalizeApp,
  normalizeBuilds,
  normalizeReviewSubmission,
  normalizeVersions,
  parseAppStoreMetadata,
  resolveLocaleWhatsNew,
  resolveMetadataLocales,
  validateMetadataLocales,
  planMetadataSync,
  planRelease,
  planScreenshotSync,
  planSubmit,
  readOptions,
  selectBuild,
  selectEditableAppInfo,
  selectSyncVersion,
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
  if (argv.includes("--metadata-only")) {
    process.env.ASC_METADATA_ONLY = "1";
    if (!process.env.ASC_ACTION) process.env.ASC_ACTION = "sync-metadata";
    if (!process.env.ASC_DRY_RUN) process.env.ASC_DRY_RUN = "1";
  }
  const localeFlag = argv.findIndex((arg) => arg === "--locale");
  if (localeFlag !== -1 && argv[localeFlag + 1] && !process.env.ASC_LOCALE) {
    process.env.ASC_LOCALE = argv[localeFlag + 1];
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

async function readVersionLocalizations(token, versionId) {
  const body = await ascRequest(
    token,
    `/v1/appStoreVersions/${encodeURIComponent(versionId)}/appStoreVersionLocalizations?limit=200`
  );
  return body?.data || [];
}

async function readWhatsNew(token, versionId, locale) {
  const localizations = await readVersionLocalizations(token, versionId);
  const match = findLocalization(localizations, locale);
  const text = match?.attributes?.whatsNew;
  return text && String(text).trim() ? String(text).trim() : null;
}

async function fetchAppInfos(token, appId) {
  const page = await ascGetAll(
    token,
    `/v1/apps/${encodeURIComponent(appId)}/appInfos?limit=50`,
    { maxPages: 1 }
  );
  return page.data;
}

async function fetchAppInfoLocalizations(token, appInfoId) {
  const body = await ascRequest(
    token,
    `/v1/appInfos/${encodeURIComponent(appInfoId)}/appInfoLocalizations?limit=50`
  );
  return body?.data || [];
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

function desiredMetadata(options, marketingVersion, locale = options.locale, {
  includeWhatsNew = true,
  primaryLocale = options.locale,
} = {}) {
  const metadata = readMetadata(options.metadataPath);
  if (!metadata.markdown) {
    return { ok: false, errors: [metadata.error || "Metadata file is missing."], fields: null };
  }
  try {
    const parsed = parseAppStoreMetadata(metadata.markdown, { marketingVersion, locale });
    if (!parsed.ok) return parsed;
    const fields = { ...parsed.fields };
    fields.whatsNew = resolveLocaleWhatsNew({
      parsedWhatsNew: fields.whatsNew,
      overrideText: options.whatsNew,
      locale,
      primaryLocale,
      includeWhatsNew,
    });
    return { ok: true, errors: [], fields };
  } catch (err) {
    return { ok: false, errors: [err?.message || String(err)], fields: null };
  }
}

function attachResolvedLocales(options) {
  const metadata = readMetadata(options.metadataPath);
  if (!metadata.markdown) {
    throw new Error(metadata.error || "Metadata file is missing.");
  }
  const locales = resolveMetadataLocales(metadata.markdown, options.locale);
  return { ...options, locales, locale: locales[0] };
}

function commandValidateMetadata(options) {
  const metadata = readMetadata(options.metadataPath);
  if (!metadata.markdown) {
    failResult({ ok: false, errors: [metadata.error || "Metadata file is missing."], warnings: [] });
    return;
  }
  const validated = validateMetadataLocales(metadata.markdown, {
    locale: options.locale,
    marketingVersion: options.version,
  });
  if (!validated.ok) {
    failResult({ ok: false, errors: validated.errors, warnings: [] });
    return;
  }
  const summary = validated.results.map((result) => ({
    locale: result.locale,
    name: result.fields.name,
    subtitle: result.fields.subtitle,
    keywords: result.fields.keywords,
    promotionalText: result.fields.promotionalText,
    descriptionChars: [...result.fields.description].length,
    whatsNewChars: result.fields.whatsNew ? [...result.fields.whatsNew].length : null,
    headingVersion: result.fields.headingVersion,
  }));
  printResult({
    ok: true,
    action: "validate-metadata",
    dryRun: true,
    wrote: false,
    metadataOnly: true,
    locales: validated.locales,
    results: summary,
  });
}

async function loadMetadataContext(token, appId, versionId, locale, { allowMissingAppInfo = false } = {}) {
  const appInfos = await fetchAppInfos(token, appId);
  const selected = selectEditableAppInfo(appInfos);
  if (!selected.ok) {
    if (!allowMissingAppInfo) {
      return { ok: false, errors: [selected.reason] };
    }
    const versionLocalizations = versionId ? await readVersionLocalizations(token, versionId) : [];
    return {
      ok: true,
      errors: [],
      warning: selected.reason,
      appInfo: null,
      appInfoLocalization: null,
      versionLocalization: versionId ? findLocalization(versionLocalizations, locale) : null,
    };
  }
  const appInfoLocalizations = await fetchAppInfoLocalizations(token, selected.appInfo.id);
  const versionLocalizations = versionId ? await readVersionLocalizations(token, versionId) : [];
  return {
    ok: true,
    errors: [],
    warning: null,
    appInfo: selected.appInfo,
    appInfoLocalization: findLocalization(appInfoLocalizations, locale),
    versionLocalization: versionId ? findLocalization(versionLocalizations, locale) : null,
  };
}

function attributesForCreate(fields, keys) {
  const attributes = {};
  for (const key of keys) {
    if (fields[key] != null && fields[key] !== "") attributes[key] = fields[key];
  }
  return attributes;
}

function attributesForPatch(changes) {
  const attributes = {};
  for (const change of changes) attributes[change.field] = change.to;
  return attributes;
}

async function applyMetadataSync(token, { appInfoId, versionId, locale, desired, plan, appInfoLocalization, versionLocalization }) {
  const results = { appInfo: null, versionLocalization: null };

  if (plan.appInfo.action === "create") {
    const created = await ascRequest(token, "/v1/appInfoLocalizations", {
      method: "POST",
      body: {
        data: {
          type: "appInfoLocalizations",
          attributes: { locale, ...attributesForCreate(desired, APP_INFO_FIELDS) },
          relationships: {
            appInfo: { data: { type: "appInfos", id: appInfoId } },
          },
        },
      },
    });
    const id = created?.data?.id;
    if (!id) throw new Error(`App Store Connect did not return an appInfoLocalization id for ${locale}.`);
    results.appInfo = { action: "created", id };
    console.log(`created ${locale} appInfoLocalization (${id})`);
  } else if (plan.appInfo.action === "update") {
    await ascRequest(token, `/v1/appInfoLocalizations/${encodeURIComponent(appInfoLocalization.id)}`, {
      method: "PATCH",
      body: {
        data: {
          type: "appInfoLocalizations",
          id: appInfoLocalization.id,
          attributes: attributesForPatch(plan.appInfo.changes),
        },
      },
    });
    results.appInfo = { action: "updated", id: appInfoLocalization.id };
    console.log(`updated ${locale} appInfoLocalization (${appInfoLocalization.id})`);
  } else {
    results.appInfo = { action: "unchanged", id: appInfoLocalization?.id || null };
  }

  if (plan.versionLocalization.action === "create") {
    const created = await ascRequest(token, "/v1/appStoreVersionLocalizations", {
      method: "POST",
      body: {
        data: {
          type: "appStoreVersionLocalizations",
          attributes: { locale, ...attributesForCreate(desired, VERSION_LOCALIZATION_FIELDS) },
          relationships: {
            appStoreVersion: { data: { type: "appStoreVersions", id: versionId } },
          },
        },
      },
    });
    const id = created?.data?.id;
    if (!id) throw new Error(`App Store Connect did not return a localization id for ${locale}.`);
    results.versionLocalization = { action: "created", id };
    console.log(`created ${locale} appStoreVersionLocalization (${id})`);
  } else if (plan.versionLocalization.action === "update") {
    await ascRequest(token, `/v1/appStoreVersionLocalizations/${encodeURIComponent(versionLocalization.id)}`, {
      method: "PATCH",
      body: {
        data: {
          type: "appStoreVersionLocalizations",
          id: versionLocalization.id,
          attributes: attributesForPatch(plan.versionLocalization.changes),
        },
      },
    });
    results.versionLocalization = { action: "updated", id: versionLocalization.id };
    console.log(`updated ${locale} appStoreVersionLocalization (${versionLocalization.id})`);
  } else {
    results.versionLocalization = { action: "unchanged", id: versionLocalization?.id || null };
  }

  return results;
}

async function prepareMetadataPlan(token, appId, { versionId, locale, desired, includeWhatsNew, allowMissingAppInfo = false }) {
  const context = await loadMetadataContext(token, appId, versionId, locale, { allowMissingAppInfo });
  if (!context.ok) return context;
  const planned = planMetadataSync({
    desired,
    currentAppInfo: context.appInfoLocalization
      ? localizationAttributes(context.appInfoLocalization, APP_INFO_FIELDS)
      : null,
    currentVersion: context.versionLocalization
      ? localizationAttributes(context.versionLocalization, VERSION_LOCALIZATION_FIELDS)
      : null,
    locale,
    includeWhatsNew,
  });
  if (!planned.ok) return planned;
  return {
    ok: true,
    errors: [],
    context,
    plan: planned.plan,
  };
}

function headerMap(requestHeaders = []) {
  const headers = {};
  for (const header of requestHeaders) {
    if (header?.name) headers[header.name] = header.value;
  }
  return headers;
}

async function uploadScreenshotBytes(filePath, operations) {
  const bytes = fs.readFileSync(filePath);
  for (const operation of operations || []) {
    const offset = Number(operation.offset || 0);
    const length = Number(operation.length || 0);
    const slice = bytes.subarray(offset, offset + length);
    const method = operation.method || "PUT";
    const response = await fetch(operation.url, {
      method,
      headers: headerMap(operation.requestHeaders),
      body: slice,
    });
    if (!response.ok) {
      const text = await response.text();
      throw new Error(
        `Screenshot upload ${method} failed (${response.status}) for ${pathBasename(filePath)}: ${text.slice(0, 300)}`
      );
    }
  }
}

function pathBasename(filePath) {
  return filePath.split(/[\\/]/).pop();
}

async function findOrCreateScreenshotSet(token, localizationId, displayType) {
  const body = await ascRequest(
    token,
    `/v1/appStoreVersionLocalizations/${encodeURIComponent(localizationId)}/appScreenshotSets?limit=50`
  );
  const existing = (body?.data || []).find(
    (item) => item.attributes?.screenshotDisplayType === displayType
  );
  if (existing) return existing.id;
  const created = await ascRequest(token, "/v1/appScreenshotSets", {
    method: "POST",
    body: {
      data: {
        type: "appScreenshotSets",
        attributes: { screenshotDisplayType: displayType },
        relationships: {
          appStoreVersionLocalization: {
            data: { type: "appStoreVersionLocalizations", id: localizationId },
          },
        },
      },
    },
  });
  const id = created?.data?.id;
  if (!id) throw new Error(`App Store Connect did not return an appScreenshotSet id for ${displayType}.`);
  return id;
}

async function deleteExistingScreenshots(token, setId) {
  const body = await ascRequest(
    token,
    `/v1/appScreenshotSets/${encodeURIComponent(setId)}/appScreenshots?limit=50`
  );
  for (const shot of body?.data || []) {
    await ascRequest(token, `/v1/appScreenshots/${encodeURIComponent(shot.id)}`, { method: "DELETE" });
    console.log(`deleted existing screenshot ${shot.id}`);
  }
}

async function uploadOneScreenshot(token, setId, shot) {
  const reserved = await ascRequest(token, "/v1/appScreenshots", {
    method: "POST",
    body: {
      data: {
        type: "appScreenshots",
        attributes: {
          fileName: shot.fileName,
          fileSize: shot.fileSize,
        },
        relationships: {
          appScreenshotSet: { data: { type: "appScreenshotSets", id: setId } },
        },
      },
    },
  });
  const id = reserved?.data?.id;
  if (!id) throw new Error(`App Store Connect did not return an appScreenshot id for ${shot.fileName}.`);
  const operations = reserved?.data?.attributes?.uploadOperations || [];
  if (operations.length === 0) {
    throw new Error(`App Store Connect returned no uploadOperations for ${shot.fileName}.`);
  }
  await uploadScreenshotBytes(shot.filePath, operations);
  await ascRequest(token, `/v1/appScreenshots/${encodeURIComponent(id)}`, {
    method: "PATCH",
    body: {
      data: {
        type: "appScreenshots",
        id,
        attributes: {
          uploaded: true,
          sourceFileChecksum: shot.checksum,
        },
      },
    },
  });
  await waitForScreenshotProcessing(token, id, shot.fileName);
  console.log(`uploaded ${shot.fileName} (${id}) md5=${shot.checksum}`);
  return id;
}

async function waitForScreenshotProcessing(token, screenshotId, fileName, {
  timeoutMs = 180_000,
  intervalMs = 2_000,
} = {}) {
  const deadline = Date.now() + timeoutMs;
  let lastState = "UNKNOWN";
  while (Date.now() <= deadline) {
    const body = await ascRequest(token, `/v1/appScreenshots/${encodeURIComponent(screenshotId)}`);
    const outcome = interpretScreenshotDeliveryState(body?.data?.attributes || {});
    lastState = outcome.state;
    if (outcome.done && outcome.ok) {
      console.log(`processed ${fileName} (${screenshotId}) assetDeliveryState=COMPLETE`);
      return outcome;
    }
    if (outcome.done && !outcome.ok) {
      throw new Error(
        `Screenshot ${fileName} (${screenshotId}) failed processing: ${outcome.reason}`
      );
    }
    await new Promise((resolve) => setTimeout(resolve, intervalMs));
  }
  throw new Error(
    `Screenshot ${fileName} (${screenshotId}) stayed ${lastState} after ${Math.round(timeoutMs / 1000)}s. Refusing to continue until App Store Connect reports COMPLETE.`
  );
}

async function applyScreenshotSync(token, localizationId, plan) {
  const setId = await findOrCreateScreenshotSet(token, localizationId, plan.displayType);
  await deleteExistingScreenshots(token, setId);
  const uploaded = [];
  for (const shot of plan.screenshots) {
    uploaded.push(await uploadOneScreenshot(token, setId, shot));
  }
  return { setId, uploaded };
}

async function executeSubmit(token, appId, plan, options = {}) {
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
    // Apple creates the editable appInfo with the new version; give it a moment to appear.
    for (let attempt = 0; attempt < 5; attempt += 1) {
      const selected = selectEditableAppInfo(await fetchAppInfos(token, appId));
      if (selected.ok) break;
      await new Promise((resolve) => setTimeout(resolve, 1000));
    }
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
  let metadataResult = null;
  let screenshotResult = null;
  if (canEdit && options.syncMetadata) {
    const locales = options.locales?.length ? options.locales : [plan.locale];
    const metadataResults = [];
    const includeWhatsNew = Boolean(plan.whatsNew.text);
    for (const locale of locales) {
      const desired = desiredMetadata(options, plan.marketingVersion, locale, {
        includeWhatsNew,
        primaryLocale: plan.locale,
      });
      if (!desired.ok) throw new Error(desired.errors.join(" "));
      const prepared = await prepareMetadataPlan(token, appId, {
        versionId,
        locale,
        desired: desired.fields,
        includeWhatsNew,
      });
      if (!prepared.ok) throw new Error(prepared.errors.join(" "));
      if (!prepared.context.appInfo?.id) {
        throw new Error("No editable appInfo is available to sync name, subtitle, and privacy policy URL.");
      }
      const applied = await applyMetadataSync(token, {
        appInfoId: prepared.context.appInfo.id,
        versionId,
        locale,
        desired: desired.fields,
        plan: prepared.plan,
        appInfoLocalization: prepared.context.appInfoLocalization,
        versionLocalization: prepared.context.versionLocalization,
      });
      metadataResults.push({ locale, ...applied });
    }
    metadataResult = metadataResults.length === 1 ? metadataResults[0] : metadataResults;
    whatsNewResult = Array.isArray(metadataResult)
      ? metadataResult.find((item) => item.locale === plan.locale)?.versionLocalization || metadataResult[0]?.versionLocalization
      : metadataResult.versionLocalization;
  } else if (canEdit && plan.whatsNew.text && plan.whatsNew.source !== "existing") {
    whatsNewResult = await upsertWhatsNew(token, versionId, plan.locale, plan.whatsNew.text);
    console.log(`${whatsNewResult.action} ${plan.locale} whatsNew (${whatsNewResult.id})`);
  }

  if (canEdit && options.screenshotsDir) {
    const screenshotPlan = planScreenshotSync({
      directory: options.screenshotsDir,
      displayType: options.screenshotDisplayType,
    });
    if (!screenshotPlan.ok) throw new Error(screenshotPlan.errors.join(" "));
    const localizationId = metadataResult?.versionLocalization?.id
      || (await readVersionLocalizations(token, versionId).then((items) => findLocalization(items, plan.locale)?.id));
    if (!localizationId) {
      throw new Error(`No ${plan.locale} version localization exists to attach screenshots.`);
    }
    screenshotResult = await applyScreenshotSync(token, localizationId, screenshotPlan.plan);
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
    metadata: metadataResult,
    screenshots: screenshotResult,
  };
}

async function previewSync(token, appId, options, {
  marketingVersion,
  versionId,
  includeWhatsNew,
  primaryLocale = options.locale,
}) {
  const preview = { metadata: null, screenshots: null, errors: [] };
  if (options.syncMetadata) {
    const locales = options.locales?.length ? options.locales : [options.locale];
    const plans = [];
    for (const locale of locales) {
      const desired = desiredMetadata(options, marketingVersion, locale, {
        includeWhatsNew,
        primaryLocale,
      });
      if (!desired.ok) {
        preview.errors.push(...desired.errors);
        continue;
      }
      const prepared = await prepareMetadataPlan(token, appId, {
        versionId,
        locale,
        desired: desired.fields,
        includeWhatsNew,
        allowMissingAppInfo: true,
      });
      if (!prepared.ok) preview.errors.push(...prepared.errors);
      else {
        plans.push(prepared.plan);
        if (prepared.context.warning) console.log(`WARN: ${prepared.context.warning}`);
        console.log(formatMetadataPlan(prepared.plan));
        console.log("");
      }
    }
    preview.metadata = plans.length === 1 ? plans[0] : plans;
  }
  if (options.screenshotsDir) {
    const screenshotPlan = planScreenshotSync({
      directory: options.screenshotsDir,
      displayType: options.screenshotDisplayType,
    });
    if (!screenshotPlan.ok) preview.errors.push(...screenshotPlan.errors);
    else {
      preview.screenshots = screenshotPlan.plan;
      console.log(formatScreenshotPlan(screenshotPlan.plan));
      console.log("");
    }
  }
  return preview;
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

  const canPreviewSync = result.plan.action !== "already-submitted"
    && (result.plan.version.action === "create" || result.plan.version.action === "reuse");
  let preview = { metadata: null, screenshots: null, errors: [] };
  if (canPreviewSync && (options.syncMetadata || options.screenshotsDir)) {
    preview = await previewSync(token, appId, options, {
      marketingVersion: result.plan.marketingVersion,
      versionId: result.plan.version.id,
      includeWhatsNew: Boolean(result.plan.whatsNew.text),
      primaryLocale: result.plan.locale,
    });
    if (preview.errors.length > 0) {
      failResult({ ok: false, errors: preview.errors, warnings: result.warnings });
      return;
    }
    if (preview.metadata) result.plan.metadataSync = preview.metadata;
    if (preview.screenshots) result.plan.screenshotSync = preview.screenshots;
    if (preview.metadata) {
      const metadataMutations = Array.isArray(preview.metadata)
        ? preview.metadata.flatMap((plan) => plan.intendedMutations)
        : preview.metadata.intendedMutations;
      result.plan.intendedMutations = [
        ...metadataMutations,
        ...(preview.screenshots?.intendedMutations || []),
        ...result.plan.intendedMutations.filter((mutation) => mutation.path !== "/v1/appStoreVersionLocalizations"),
      ];
    } else if (preview.screenshots) {
      result.plan.intendedMutations = [
        ...preview.screenshots.intendedMutations,
        ...result.plan.intendedMutations,
      ];
    }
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
  const executed = await executeSubmit(token, appId, result.plan, options);
  printResult({ ...executed, warnings: result.warnings });
}

async function commandSync(token, appId, options) {
  const versionsPage = await fetchVersions(token, appId);
  const selected = selectSyncVersion(normalizeVersions(versionsPage.data), options.version);
  if (!selected.ok) {
    failResult({ ok: false, errors: [selected.reason], warnings: [] });
    return;
  }
  const preview = await previewSync(token, appId, { ...options, syncMetadata: true }, {
    marketingVersion: selected.version.versionString,
    versionId: selected.version.id,
    includeWhatsNew: true,
  });
  if (preview.errors.length > 0) {
    failResult({ ok: false, errors: preview.errors, warnings: [] });
    return;
  }
  if (options.dryRun) {
    printResult({
      ok: true,
      action: "sync",
      dryRun: true,
      wrote: false,
      version: {
        id: selected.version.id,
        versionString: selected.version.versionString,
        state: selected.version.state,
      },
      metadata: preview.metadata,
      screenshots: preview.screenshots,
    });
    return;
  }

  const locales = options.locales?.length ? options.locales : [options.locale];
  const metadataResults = [];
  for (const locale of locales) {
    const desired = desiredMetadata(options, selected.version.versionString, locale, {
      includeWhatsNew: true,
      primaryLocale: options.locale,
    });
    if (!desired.ok) {
      failResult({ ok: false, errors: desired.errors, warnings: [] });
      return;
    }
    const prepared = await prepareMetadataPlan(token, appId, {
      versionId: selected.version.id,
      locale,
      desired: desired.fields,
      includeWhatsNew: true,
    });
    if (!prepared.ok) {
      failResult({ ok: false, errors: prepared.errors, warnings: [] });
      return;
    }
    const metadata = await applyMetadataSync(token, {
      appInfoId: prepared.context.appInfo.id,
      versionId: selected.version.id,
      locale,
      desired: desired.fields,
      plan: prepared.plan,
      appInfoLocalization: prepared.context.appInfoLocalization,
      versionLocalization: prepared.context.versionLocalization,
    });
    metadataResults.push({ locale, ...metadata });
  }
  let screenshots = null;
  if (options.screenshotsDir) {
    const primary = metadataResults[0];
    const localizationId = primary?.versionLocalization?.id;
    if (!localizationId) {
      throw new Error(`No ${locales[0]} version localization exists to attach screenshots.`);
    }
    screenshots = await applyScreenshotSync(token, localizationId, preview.screenshots);
  }
  printResult({
    ok: true,
    action: "sync",
    dryRun: false,
    wrote: true,
    versionId: selected.version.id,
    versionString: selected.version.versionString,
    metadata: metadataResults.length === 1 ? metadataResults[0] : metadataResults,
    screenshots,
  });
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
  if (options.metadataOnly) {
    commandValidateMetadata(options);
    return;
  }
  const resolved = (options.action === "sync" || options.action === "submit")
    ? attachResolvedLocales(options)
    : options;
  const { appId, token } = await loadCredentials();
  if (resolved.action === "check") {
    await commandCheck(token, appId);
    return;
  }
  if (resolved.action === "submit") {
    await commandSubmit(token, appId, resolved);
    return;
  }
  if (resolved.action === "sync") {
    await commandSync(token, appId, resolved);
    return;
  }
  await commandRelease(token, appId, resolved);
}

main().catch((err) => {
  console.error(explainFailure(err));
  if (err?.stack && process.env.ASC_DEBUG === "1") console.error(err.stack);
  process.exit(1);
});
