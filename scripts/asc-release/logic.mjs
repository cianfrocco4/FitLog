/**
 * Pure planning for the App Store Connect release workflow.
 * No network and no secrets. scripts/asc-release/run.mjs performs the writes.
 */

import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";

export const EDITABLE_STATES = new Set([
  "PREPARE_FOR_SUBMISSION",
  "DEVELOPER_REJECTED",
  "REJECTED",
  "METADATA_REJECTED",
  "INVALID_BINARY",
]);

/** Shipped (or previously shipped) versions do not occupy the editable slot. */
const HISTORICAL_STATES = new Set([
  "READY_FOR_SALE",
  "READY_FOR_DISTRIBUTION",
  "REPLACED_WITH_NEW_VERSION",
  "REMOVED_FROM_SALE",
  "DEVELOPER_REMOVED_FROM_SALE",
]);

const LIVE_STATES = new Set(["READY_FOR_SALE", "READY_FOR_DISTRIBUTION"]);

/** Apple already has the version. Re-running submit should not mutate it. */
const ALREADY_SUBMITTED_STATES = new Set([
  "WAITING_FOR_REVIEW",
  "IN_REVIEW",
  "ACCEPTED",
  "PROCESSING_FOR_APP_STORE",
  "PROCESSING_FOR_DISTRIBUTION",
  "PENDING_APPLE_RELEASE",
]);

const ALREADY_RELEASING_STATES = new Set([
  "PENDING_APPLE_RELEASE",
  "PROCESSING_FOR_APP_STORE",
  "PROCESSING_FOR_DISTRIBUTION",
  "READY_FOR_SALE",
  "READY_FOR_DISTRIBUTION",
  "PREORDER_READY_FOR_SALE",
]);

const RELEASE_TYPES = new Set(["AFTER_APPROVAL", "MANUAL"]);
const ACTIONS = new Set(["check", "submit", "release", "sync", "sync-metadata"]);
const MUTATING_ACTIONS = new Set(["submit", "release", "sync", "sync-metadata"]);
const WHATS_NEW_LIMIT = 4000;

export const DEFAULT_APP_STORE_LOCALE = "en-US";
const APP_STORE_LOCALE_RE = /^[A-Za-z]{2,3}(?:-[A-Za-z0-9]{2,8})*$/;
const LOCALE_HEADING_SUFFIX_RE = /\(([A-Za-z]{2,3}(?:-[A-Za-z0-9]{2,8})*)\)\s*$/;

export const METADATA_LIMITS = {
  name: 30,
  subtitle: 30,
  keywords: 100,
  promotionalText: 170,
  description: 4000,
  whatsNew: 4000,
};

export const APP_INFO_FIELDS = ["name", "subtitle", "privacyPolicyUrl"];
export const VERSION_LOCALIZATION_FIELDS = [
  "description",
  "keywords",
  "promotionalText",
  "supportUrl",
  "marketingUrl",
  "whatsNew",
];

/** Portrait and landscape sizes accepted by App Store Connect. */
export const SCREENSHOT_DISPLAY_SIZES = {
  APP_IPHONE_67: [
    [1320, 2868],
    [2868, 1320],
    [1290, 2796],
    [2796, 1290],
    [1260, 2736],
    [2736, 1260],
  ],
  APP_IPHONE_65: [
    [1284, 2778],
    [2778, 1284],
    [1242, 2688],
    [2688, 1242],
  ],
};

/** Subfolder beside the resolved iPhone screenshot directory (see planWatchScreenshotSync). */
export const WATCH_SCREENSHOT_SUBDIR = "watch";
export const WATCH_SCREENSHOT_DISPLAY_TYPE = "APP_WATCH_ULTRA";
/** Ultra / Ultra 2 and Ultra 3 (series) portrait sizes accepted for APP_WATCH_ULTRA. */
export const WATCH_SCREENSHOT_SIZES = [
  [410, 502],
  [422, 514],
];
export const WATCH_SCREENSHOT_WIDTH = 422;
export const WATCH_SCREENSHOT_HEIGHT = 514;

function isWatchScreenshotSize(width, height) {
  return WATCH_SCREENSHOT_SIZES.some(([w, h]) => w === width && h === height);
}

const PNG_SIGNATURE = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
const MAX_SCREENSHOTS = 10;

/** null = unset, true = dry run, false = perform writes. Anything else throws. */
export function parseDryRun(value) {
  if (value == null || String(value).trim() === "") return null;
  const text = String(value).trim().toLowerCase();
  if (text === "1" || text === "true" || text === "yes") return true;
  if (text === "0" || text === "false" || text === "no") return false;
  throw new Error(`ASC_DRY_RUN must be 1 or 0 (got ${JSON.stringify(String(value))}).`);
}

/** Turn a GitHub Actions single-line input into multiline release notes. */
export function normalizeWhatsNewInput(value) {
  let text = String(value ?? "").trim();
  if (!text) return "";
  if (text.includes("\\n") && !text.includes("\n")) {
    text = text.replace(/\\n/g, "\n").trim();
  }
  return text;
}

function blankToNull(value) {
  const text = String(value ?? "").trim();
  return text ? text : null;
}

/**
 * dryRun null means the caller did not say. submit/release refuse that,
 * so a local shell without ASC_DRY_RUN cannot publish by accident.
 * The GitHub Action sets ASC_DRY_RUN to 1 or 0. true/false/yes/no are also accepted.
 */
export function readOptions(env, { cwd = process.cwd() } = {}) {
  const metadataOnlyRequested = parseMetadataOnly(env.ASC_METADATA_ONLY);
  const rawAction = String(env.ASC_ACTION || (metadataOnlyRequested ? "sync-metadata" : "")).trim().toLowerCase();
  if (!ACTIONS.has(rawAction)) {
    throw new Error(
      `Action must be check, submit, release, sync, or sync-metadata (got ${rawAction ? JSON.stringify(rawAction) : "empty"}).`
    );
  }
  const action = rawAction === "sync-metadata" ? "sync" : rawAction;
  const releaseTypeRaw = String(env.ASC_RELEASE_TYPE || "AFTER_APPROVAL").trim() || "AFTER_APPROVAL";
  if (action === "submit" && !RELEASE_TYPES.has(releaseTypeRaw)) {
    throw new Error(
      `release_type must be AFTER_APPROVAL or MANUAL (got ${JSON.stringify(releaseTypeRaw)}).`
    );
  }
  const releaseType = RELEASE_TYPES.has(releaseTypeRaw) ? releaseTypeRaw : "AFTER_APPROVAL";
  const whatsNew = normalizeWhatsNewInput(env.ASC_WHATS_NEW);
  if (whatsNew.length > WHATS_NEW_LIMIT) {
    throw new Error(
      `whats_new is ${whatsNew.length} characters (Apple's limit is ${WHATS_NEW_LIMIT}).`
    );
  }
  const locale = String(env.ASC_LOCALE || DEFAULT_APP_STORE_LOCALE).trim() || DEFAULT_APP_STORE_LOCALE;
  assertLocaleSelector(locale);
  const metadataOnly = parseMetadataOnly(env.ASC_METADATA_ONLY);
  const dryRun = parseDryRun(env.ASC_DRY_RUN);
  if (MUTATING_ACTIONS.has(rawAction) && dryRun === null && !metadataOnly) {
    throw new Error(
      `Refusing to ${action} because ASC_DRY_RUN is unset. Set ASC_DRY_RUN=1 to validate, or ASC_DRY_RUN=0 to mutate App Store Connect.`
    );
  }
  const metadataPath = String(env.ASC_METADATA_PATH || "APP_STORE_METADATA.md").trim() || "APP_STORE_METADATA.md";
  const syncMetadata = parseSyncMetadata(env.ASC_SYNC_METADATA, action);
  const screenshotsDir = blankToNull(env.ASC_SCREENSHOTS_DIR);
  const screenshotDisplayType = String(env.ASC_SCREENSHOT_DISPLAY_TYPE || "AUTO").trim() || "AUTO";
  if (screenshotsDir && action !== "submit" && action !== "sync") {
    throw new Error("Screenshot sync runs only with the submit or sync action.");
  }
  return {
    action,
    version: blankToNull(env.ASC_VERSION),
    buildNumber: blankToNull(env.ASC_BUILD_NUMBER),
    releaseType,
    whatsNew,
    locale,
    locales: null,
    metadataOnly,
    dryRun: metadataOnly ? true : dryRun === true,
    metadataPath: path.isAbsolute(metadataPath) ? metadataPath : path.join(cwd, metadataPath),
    syncMetadata,
    screenshotsDir: screenshotsDir
      ? (path.isAbsolute(screenshotsDir) ? screenshotsDir : path.join(cwd, screenshotsDir))
      : null,
    screenshotDisplayType,
  };
}

export function parseMetadataOnly(value) {
  if (value == null || String(value).trim() === "") return false;
  const parsed = parseDryRun(value);
  return parsed === true;
}

export function isAppStoreLocale(value) {
  return APP_STORE_LOCALE_RE.test(String(value ?? "").trim());
}

export function assertLocaleSelector(locale) {
  const raw = String(locale ?? "").trim();
  if (!raw) {
    throw new Error("locale is empty. Use en-US, another App Store locale, or all.");
  }
  if (raw.toLowerCase() === "all") return "all";
  const parts = raw.split(",").map((part) => part.trim()).filter(Boolean);
  if (parts.length === 0) {
    throw new Error(`locale ${JSON.stringify(raw)} is not a valid App Store locale (example: en-US).`);
  }
  if (parts.some((part) => part.toLowerCase() === "all")) {
    throw new Error('locale "all" cannot be combined with other locales.');
  }
  for (const part of parts) {
    if (!isAppStoreLocale(part)) {
      throw new Error(
        `locale ${JSON.stringify(part)} is not a valid App Store locale (example: en-US).`
      );
    }
  }
  return parts.length === 1 ? parts[0] : parts.join(",");
}

export function localeFromHeading(heading) {
  const match = String(heading ?? "").match(LOCALE_HEADING_SUFFIX_RE);
  return match ? match[1] : DEFAULT_APP_STORE_LOCALE;
}

function headingMatchesLocale(heading, locale) {
  const wanted = String(locale || DEFAULT_APP_STORE_LOCALE);
  const found = localeFromHeading(heading);
  if (wanted.toLowerCase() === DEFAULT_APP_STORE_LOCALE.toLowerCase()) {
    return found.toLowerCase() === DEFAULT_APP_STORE_LOCALE.toLowerCase();
  }
  return found.toLowerCase() === wanted.toLowerCase();
}

function localizationsSection(markdown) {
  const source = String(markdown ?? "");
  const match = source.match(/^##\s+Localizations\s*$/m);
  if (!match) return "";
  return source.slice((match.index ?? 0) + match[0].length);
}

/**
 * en-US plus every locale that has a configured heading under ## Localizations.
 * Document order is preserved after en-US.
 */
export function listConfiguredLocales(markdown) {
  const locales = [DEFAULT_APP_STORE_LOCALE];
  const seen = new Set([DEFAULT_APP_STORE_LOCALE.toLowerCase()]);
  const section = localizationsSection(markdown);
  if (!section.trim()) return locales;

  const headingRe = /^#{2,3}\s+(?:Name|Subtitle|Keywords|Promotional text|Description|.+)\s*$/gim;
  for (const match of section.matchAll(headingRe)) {
    const heading = match[0];
    const locale = localeFromHeading(heading);
    if (locale.toLowerCase() === DEFAULT_APP_STORE_LOCALE.toLowerCase()) {
      const bare = heading.match(/^###\s+([A-Za-z]{2,3}(?:-[A-Za-z0-9]{2,8})*)\s*$/);
      if (!bare) continue;
      const bareLocale = bare[1];
      if (!seen.has(bareLocale.toLowerCase())) {
        seen.add(bareLocale.toLowerCase());
        locales.push(bareLocale);
      }
      continue;
    }
    if (!seen.has(locale.toLowerCase())) {
      seen.add(locale.toLowerCase());
      locales.push(locale);
    }
  }

  const bareLocaleRe = /^###\s+([A-Za-z]{2,3}(?:-[A-Za-z0-9]{2,8})*)\s*$/gm;
  for (const match of section.matchAll(bareLocaleRe)) {
    const locale = match[1];
    if (!seen.has(locale.toLowerCase())) {
      seen.add(locale.toLowerCase());
      locales.push(locale);
    }
  }
  return locales;
}

export function resolveMetadataLocales(markdown, localeSelector = DEFAULT_APP_STORE_LOCALE) {
  const configured = listConfiguredLocales(markdown);
  const raw = String(localeSelector ?? DEFAULT_APP_STORE_LOCALE).trim() || DEFAULT_APP_STORE_LOCALE;
  if (raw.toLowerCase() === "all") return configured;

  const requested = raw.split(",").map((part) => part.trim()).filter(Boolean);
  const resolved = [];
  for (const locale of requested) {
    const match = configured.find((item) => item.toLowerCase() === locale.toLowerCase());
    if (!match) {
      throw new Error(
        `Locale ${JSON.stringify(locale)} is not configured in APP_STORE_METADATA.md (configured: ${configured.join(", ")}). Refusing to fall back to ${DEFAULT_APP_STORE_LOCALE}.`
      );
    }
    if (!resolved.some((item) => item.toLowerCase() === match.toLowerCase())) {
      resolved.push(match);
    }
  }
  if (resolved.length === 0) {
    throw new Error(
      `Locale ${JSON.stringify(raw)} is not configured in APP_STORE_METADATA.md (configured: ${configured.join(", ")}). Refusing to fall back to ${DEFAULT_APP_STORE_LOCALE}.`
    );
  }
  return resolved;
}

export function requireConfiguredLocale(markdown, locale = DEFAULT_APP_STORE_LOCALE) {
  const [resolved] = resolveMetadataLocales(markdown, locale);
  return resolved;
}

/** Submit defaults to syncing metadata. check/release ignore the flag. */
export function parseSyncMetadata(value, action) {
  if (action === "sync") return true;
  if (action !== "submit") return false;
  if (value == null || String(value).trim() === "") return true;
  const parsed = parseDryRun(value);
  if (parsed === null) return true;
  return parsed;
}

export function compareBuildNumbers(a, b) {
  const left = String(a).split(".");
  const right = String(b).split(".");
  const length = Math.max(left.length, right.length);
  for (let i = 0; i < length; i += 1) {
    const ai = left[i] ?? "0";
    const bi = right[i] ?? "0";
    const aNum = /^\d+$/.test(ai) ? Number(ai) : null;
    const bNum = /^\d+$/.test(bi) ? Number(bi) : null;
    if (aNum != null && bNum != null) {
      if (aNum !== bNum) return aNum - bNum;
    } else {
      const cmp = ai.localeCompare(bi);
      if (cmp !== 0) return cmp;
    }
  }
  return 0;
}

function compareBuildsDesc(a, b) {
  const date = String(b.uploadedDate || "").localeCompare(String(a.uploadedDate || ""));
  if (date !== 0) return date;
  return compareBuildNumbers(b.buildNumber, a.buildNumber);
}

export function indexIncluded(included = []) {
  const map = new Map();
  for (const item of included) {
    if (item?.type && item?.id) map.set(`${item.type}:${item.id}`, item);
  }
  return map;
}

export function versionStates(attributes = {}) {
  const appVersionState = attributes.appVersionState || "";
  const appStoreState = attributes.appStoreState || "";
  return {
    appVersionState,
    appStoreState,
    state: appVersionState || appStoreState,
  };
}

export function normalizeApp(resource) {
  const attributes = resource?.attributes || {};
  return {
    id: resource?.id || "",
    name: attributes.name || "",
    bundleId: attributes.bundleId || "",
  };
}

export function normalizeBuild(resource, includedIndex = new Map()) {
  const preId = resource.relationships?.preReleaseVersion?.data?.id;
  const pre = preId ? includedIndex.get(`preReleaseVersions:${preId}`) : undefined;
  const attributes = resource.attributes || {};
  return {
    id: resource.id,
    buildNumber: attributes.version == null ? "" : String(attributes.version),
    uploadedDate: attributes.uploadedDate || "",
    processingState: attributes.processingState || "",
    expired: attributes.expired === true,
    buildAudienceType: attributes.buildAudienceType || "",
    usesNonExemptEncryption: Object.prototype.hasOwnProperty.call(attributes, "usesNonExemptEncryption")
      ? attributes.usesNonExemptEncryption
      : null,
    marketingVersion: pre?.attributes?.version || "",
    platform: pre?.attributes?.platform || "",
  };
}

export function normalizeBuilds(resources = [], included = []) {
  const index = included instanceof Map ? included : indexIncluded(included);
  return resources.map((resource) => normalizeBuild(resource, index));
}

export function normalizeVersion(resource) {
  const attributes = resource.attributes || {};
  const buildRel = resource.relationships?.build?.data;
  return {
    id: resource.id,
    platform: attributes.platform || "IOS",
    versionString: attributes.versionString || "",
    releaseType: attributes.releaseType || "",
    createdDate: attributes.createdDate || "",
    buildId: buildRel?.id || null,
    ...versionStates(attributes),
  };
}

export function normalizeVersions(resources = []) {
  return resources.map((resource) => normalizeVersion(resource));
}

export function summarizeSubmissionItems(items = []) {
  const appStoreVersionIds = [];
  let otherItemCount = 0;
  for (const item of items) {
    const versionId = item.relationships?.appStoreVersion?.data?.id;
    if (versionId) appStoreVersionIds.push(versionId);
    else if (item?.id) otherItemCount += 1;
  }
  return { appStoreVersionIds, otherItemCount };
}

export function normalizeReviewSubmission(resource, items = []) {
  const attributes = resource.attributes || {};
  const summary = summarizeSubmissionItems(items);
  return {
    id: resource.id,
    state: attributes.state || "",
    platform: attributes.platform || "",
    submittedDate: attributes.submittedDate || null,
    ...summary,
  };
}

function isEligibleBuild(build) {
  if (build.processingState !== "VALID") return false;
  if (build.expired) return false;
  if (build.buildAudienceType === "INTERNAL_ONLY") return false;
  if (build.platform && build.platform !== "IOS") return false;
  return true;
}

function formatBuildRejectReason(build) {
  const bits = [`#${build.buildNumber || "?"}`, build.processingState || "UNKNOWN"];
  if (build.expired) bits.push("expired");
  if (build.buildAudienceType === "INTERNAL_ONLY") bits.push("INTERNAL_ONLY");
  if (build.platform && build.platform !== "IOS") bits.push(build.platform);
  if (build.marketingVersion) bits.push(`version ${build.marketingVersion}`);
  return bits.join(" ");
}

export function selectBuild(builds, { buildNumber = null, marketingVersion = null } = {}) {
  const list = Array.isArray(builds) ? builds : [];
  const wantedNumber = buildNumber == null || buildNumber === "" ? null : String(buildNumber);
  const numbered = wantedNumber
    ? list.filter((build) => String(build.buildNumber) === wantedNumber)
    : list;

  if (wantedNumber && numbered.length === 0) {
    return {
      ok: false,
      build: null,
      reason: `No TestFlight build with CFBundleVersion ${wantedNumber} was returned by App Store Connect.`,
    };
  }

  const versionScoped = marketingVersion
    ? numbered.filter((build) => build.marketingVersion === marketingVersion)
    : numbered;

  if (marketingVersion && versionScoped.length === 0) {
    if (wantedNumber) {
      const known = [...new Set(numbered.map((build) => build.marketingVersion || "(no preReleaseVersion)"))].join(", ");
      return {
        ok: false,
        build: null,
        reason: `Build ${wantedNumber} does not belong to marketing version ${marketingVersion} (found ${known}).`,
      };
    }
    return {
      ok: false,
      build: null,
      reason: `No TestFlight build found for marketing version ${marketingVersion}.`,
    };
  }

  const eligible = versionScoped.filter(isEligibleBuild);
  if (eligible.length === 0) {
    const detail = versionScoped.map(formatBuildRejectReason).slice(0, 8).join("; ");
    const scope = [
      wantedNumber ? `build ${wantedNumber}` : null,
      marketingVersion ? `version ${marketingVersion}` : "the latest builds",
    ].filter(Boolean).join(" / ");
    return {
      ok: false,
      build: null,
      reason: `No VALID, unexpired, App Store-eligible iOS build for ${scope}. ${detail}`.trim(),
    };
  }

  eligible.sort(compareBuildsDesc);
  return { ok: true, build: eligible[0], reason: null };
}

function iosVersions(versions) {
  return (versions || []).filter((version) => !version.platform || version.platform === "IOS");
}

export function isFirstAppStoreRelease(versions, { truncated = false } = {}) {
  const shipped = iosVersions(versions).some((version) => (
    LIVE_STATES.has(version.state)
    || version.state === "REPLACED_WITH_NEW_VERSION"
    || version.state === "REMOVED_FROM_SALE"
    || version.state === "DEVELOPER_REMOVED_FROM_SALE"
    || version.state === "PREORDER_READY_FOR_SALE"
  ));
  if (shipped) return false;
  // A truncated history might hide the live version. Require What's New.
  if (truncated) return false;
  return true;
}

function publicBuild(build) {
  return {
    id: build.id,
    buildNumber: build.buildNumber,
    marketingVersion: build.marketingVersion || null,
    processingState: build.processingState,
    uploadedDate: build.uploadedDate || null,
    usesNonExemptEncryption: build.usesNonExemptEncryption ?? null,
  };
}

function publicVersion(version) {
  return {
    id: version.id,
    versionString: version.versionString,
    state: version.state || null,
    appVersionState: version.appVersionState || null,
    appStoreState: version.appStoreState || null,
    releaseType: version.releaseType || null,
    buildId: version.buildId || null,
  };
}

export function planAppStoreVersion(versions, { marketingVersion, releaseType, build }) {
  const ios = iosVersions(versions);
  const match = ios.find((version) => version.versionString === marketingVersion);
  if (match) {
    const state = match.state;
    if (EDITABLE_STATES.has(state)) {
      return { action: "reuse", version: match, releaseType };
    }
    if (state === "PENDING_DEVELOPER_RELEASE") {
      return {
        action: "blocked",
        reason: `Version ${marketingVersion} is PENDING_DEVELOPER_RELEASE. Run the release action instead of submit. releaseType AFTER_APPROVAL never stops in this state; Apple releases it after approval.`,
      };
    }
    if (LIVE_STATES.has(state) || state === "PREORDER_READY_FOR_SALE") {
      return {
        action: "blocked",
        reason: `Version ${marketingVersion} is already ${state}. Bump MARKETING_VERSION and upload a new Xcode Cloud build before submitting.`,
      };
    }
    if (state === "WAITING_FOR_EXPORT_COMPLIANCE") {
      return {
        action: "blocked",
        reason: `Version ${marketingVersion} is WAITING_FOR_EXPORT_COMPLIANCE. Answer export compliance for the build in App Store Connect. This app's Info.plist sets ITSAppUsesNonExemptEncryption to false.`,
      };
    }
    if (state === "READY_FOR_REVIEW") {
      if (match.buildId && build && match.buildId === build.id) {
        return { action: "submit-only", version: match, releaseType };
      }
      return {
        action: "blocked",
        reason: `Version ${marketingVersion} is READY_FOR_REVIEW${match.buildId ? ` with build ${match.buildId}` : ""}. Move it back to Prepare for Submission before attaching a different build.`,
      };
    }
    if (ALREADY_SUBMITTED_STATES.has(state)) {
      if (match.buildId && build && match.buildId === build.id) {
        return { action: "already-submitted", version: match };
      }
      if (!match.buildId) {
        return {
          action: "blocked",
          reason: `Version ${marketingVersion} is ${state}, and the attached build could not be confirmed. Refusing to submit it again.`,
        };
      }
      return {
        action: "blocked",
        reason: `Version ${marketingVersion} is ${state} with a different build attached (${match.buildId}). Reject that submission in App Store Connect before attaching build ${build.buildNumber}.`,
      };
    }
    return {
      action: "blocked",
      reason: `Version ${marketingVersion} is ${state || "UNKNOWN"} and cannot be edited or submitted.`,
    };
  }

  const blocking = ios.filter((version) => !HISTORICAL_STATES.has(version.state));
  if (blocking.length > 0) {
    const existing = blocking
      .map((version) => `${version.versionString} (${version.state || "UNKNOWN"})`)
      .join(", ");
    return {
      action: "blocked",
      reason: `Cannot create iOS ${marketingVersion} while another version is still open: ${existing}. Apple allows one in-progress version per platform.`,
    };
  }

  return { action: "create", versionString: marketingVersion, releaseType };
}

const WHATS_NEW_HEADING_SOURCE = "^##\\s+What['’]s new\\b.*$";
const FENCE_LINE_RE = /^ {0,3}(`{3,}|~{3,})(.*)$/;

/**
 * First backtick fence after a What's New heading.
 * A shorter fence or a tilde line inside the notes is content.
 * A level-2 heading before this fence closes means it was never closed;
 * fences in later sections are not part of the decision.
 */
function parseWhatsNewSection(rest) {
  const lines = rest.split(/\r?\n/);
  let openLength = 0;
  const bodyLines = [];
  let started = false;

  for (const line of lines) {
    const fence = line.match(FENCE_LINE_RE);
    if (!started) {
      if (/^#{1,6}\s/.test(line)) break;
      if (fence && fence[1][0] === "`") {
        started = true;
        openLength = fence[1].length;
      }
      continue;
    }

    if (fence && fence[1][0] === "`" && fence[1].length >= openLength && fence[2].trim() === "") {
      const body = bodyLines.join("\n").replace(/^\n/, "").replace(/\s+$/, "");
      return { hasFence: true, unclosed: false, body };
    }
    if (/^#{2,6}\s/.test(line)) {
      return { hasFence: true, unclosed: true, body: null };
    }
    bodyLines.push(line);
  }

  if (started) return { hasFence: true, unclosed: true, body: null };
  return { hasFence: false, unclosed: false, body: null };
}

export function parseWhatsNew(markdown, { marketingVersion = null, locale = DEFAULT_APP_STORE_LOCALE } = {}) {
  const source = String(markdown ?? "");
  const wantedLocale = String(locale || DEFAULT_APP_STORE_LOCALE).trim() || DEFAULT_APP_STORE_LOCALE;
  if (!source.trim()) {
    return { text: null, reason: "metadata file is empty", headingVersion: null, matched: false };
  }
  if (wantedLocale.toLowerCase() !== DEFAULT_APP_STORE_LOCALE.toLowerCase()) {
    requireConfiguredLocale(source, wantedLocale);
  }
  const sections = [];
  const headingRe = new RegExp(WHATS_NEW_HEADING_SOURCE, "gim");
  for (const match of source.matchAll(headingRe)) {
    const heading = match[0];
    if (!headingMatchesLocale(heading, wantedLocale)) continue;
    const versionMatch = heading.match(/\b(\d+\.\d+(?:\.\d+)?)\b/);
    const headingVersion = versionMatch ? versionMatch[1] : null;
    const start = (match.index ?? 0) + heading.length;
    const parsed = parseWhatsNewSection(source.slice(start));
    sections.push({ headingVersion, locale: localeFromHeading(heading), ...parsed });
  }
  if (sections.length === 0) {
    const reason = wantedLocale.toLowerCase() === DEFAULT_APP_STORE_LOCALE.toLowerCase()
      ? "APP_STORE_METADATA.md has no What's New heading"
      : `APP_STORE_METADATA.md has no What's New heading for locale ${wantedLocale}`;
    if (wantedLocale.toLowerCase() !== DEFAULT_APP_STORE_LOCALE.toLowerCase()) {
      throw new Error(`${reason}. Refusing to fall back to ${DEFAULT_APP_STORE_LOCALE}.`);
    }
    return {
      text: null,
      reason,
      headingVersion: null,
      matched: false,
    };
  }

  let section = sections[0];
  if (marketingVersion) {
    const matched = sections.find((item) => item.headingVersion === marketingVersion);
    if (!matched) {
      const found = sections.map((item) => item.headingVersion || "unversioned").join(", ");
      const reason = wantedLocale.toLowerCase() === DEFAULT_APP_STORE_LOCALE.toLowerCase()
        ? `APP_STORE_METADATA.md What's New does not include ${marketingVersion} (found ${found})`
        : `APP_STORE_METADATA.md What's New for locale ${wantedLocale} does not include ${marketingVersion} (found ${found})`;
      if (wantedLocale.toLowerCase() !== DEFAULT_APP_STORE_LOCALE.toLowerCase()) {
        throw new Error(`${reason}. Refusing to fall back to ${DEFAULT_APP_STORE_LOCALE}.`);
      }
      return {
        text: null,
        reason,
        headingVersion: sections[0].headingVersion,
        matched: false,
      };
    }
    section = matched;
  }
  if (section.unclosed) {
    return {
      text: null,
      reason: "What's New code fence is not closed",
      headingVersion: section.headingVersion,
      matched: true,
    };
  }
  if (!section.hasFence) {
    return {
      text: null,
      reason: "What's New heading has no fenced code block",
      headingVersion: section.headingVersion,
      matched: true,
    };
  }
  if (!section.body || !section.body.trim()) {
    return {
      text: null,
      reason: "What's New code block is empty",
      headingVersion: section.headingVersion,
      matched: true,
    };
  }
  if (section.body.length > WHATS_NEW_LIMIT) {
    return {
      text: null,
      reason: `What's New is ${section.body.length} characters (Apple's limit is ${WHATS_NEW_LIMIT})`,
      headingVersion: section.headingVersion,
      matched: true,
    };
  }
  return { text: section.body, reason: null, headingVersion: section.headingVersion, matched: true };
}

function planReview({ versionAction, versionId, marketingVersion, openReviewSubmissions }) {
  const open = (openReviewSubmissions || []).filter((submission) => (
    submission.state === "READY_FOR_REVIEW"
    && (!submission.platform || submission.platform === "IOS")
  ));
  if (open.length > 1) {
    return {
      ok: false,
      reason: `Multiple READY_FOR_REVIEW submissions (${open.map((submission) => submission.id).join(", ")}). Resolve them in App Store Connect before submitting.`,
    };
  }
  if (open.length === 0) {
    return { ok: true, action: "create", id: null, alreadyIncludesVersion: false };
  }
  const submission = open[0];
  const ids = submission.appStoreVersionIds || [];
  const others = submission.otherItemCount || 0;
  if (versionAction === "create") {
    if (ids.length > 0 || others > 0) {
      return {
        ok: false,
        reason: `Open review submission ${submission.id} already has items. Empty it in App Store Connect before creating iOS ${marketingVersion}.`,
      };
    }
    return { ok: true, action: "reuse", id: submission.id, alreadyIncludesVersion: false };
  }
  const hasThis = Boolean(versionId) && ids.includes(versionId);
  const hasOtherVersions = ids.some((id) => id !== versionId);
  if (hasOtherVersions || others > 0) {
    return {
      ok: false,
      reason: `Open review submission ${submission.id} includes other items. This workflow will not submit those alongside the version. Remove them in App Store Connect first.`,
    };
  }
  return {
    ok: true,
    action: "reuse",
    id: submission.id,
    alreadyIncludesVersion: hasThis,
  };
}

function resolveWhatsNew({
  whatsNewText,
  metadataMarkdown,
  metadataReadError,
  existingWhatsNew,
  marketingVersion,
  isFirstRelease,
  locale = DEFAULT_APP_STORE_LOCALE,
}) {
  const warnings = [];
  if (isFirstRelease) {
    if (whatsNewText || metadataMarkdown) {
      warnings.push("First App Store version has no What's New field; localization whatsNew will not be set.");
    }
    return { ok: true, whatsNew: { source: "none", text: null }, warnings };
  }
  if (whatsNewText) {
    return { ok: true, whatsNew: { source: "input", text: whatsNewText }, warnings };
  }
  if (metadataMarkdown != null) {
    const parsed = parseWhatsNew(metadataMarkdown, { marketingVersion, locale });
    if (parsed.text) {
      return {
        ok: true,
        whatsNew: { source: "metadata", text: parsed.text, headingVersion: parsed.headingVersion },
        warnings,
      };
    }
    if (parsed.matched) {
      return {
        ok: false,
        reason: `${parsed.reason} Refusing to keep the What's New text already on the version.`,
        warnings,
      };
    }
    if (existingWhatsNew) {
      warnings.push(parsed.reason);
      return { ok: true, whatsNew: { source: "existing", text: existingWhatsNew }, warnings };
    }
    return { ok: false, reason: parsed.reason, warnings };
  }
  if (existingWhatsNew) {
    return { ok: true, whatsNew: { source: "existing", text: existingWhatsNew }, warnings };
  }
  return {
    ok: false,
    reason: metadataReadError
      || "What's New is required for an update. Pass whats_new or add a matching section to APP_STORE_METADATA.md.",
    warnings,
  };
}

function reviewMutations(review) {
  const mutations = [];
  if (review.action === "create") {
    mutations.push({
      method: "POST",
      path: "/v1/reviewSubmissions",
      purpose: "Create an iOS review submission",
    });
  }
  if (!review.alreadyIncludesVersion) {
    mutations.push({
      method: "POST",
      path: "/v1/reviewSubmissionItems",
      purpose: "Attach the App Store version to the review submission",
    });
  }
  mutations.push({
    method: "PATCH",
    path: `/v1/reviewSubmissions/${review.id || "{new-submission-id}"}`,
    purpose: "Submit for App Review (submitted=true)",
  });
  return mutations;
}

export function planSubmit({
  builds,
  versions,
  buildNumber = null,
  marketingVersion = null,
  releaseType = "AFTER_APPROVAL",
  whatsNewText = "",
  metadataMarkdown = null,
  metadataReadError = null,
  existingWhatsNew = null,
  openReviewSubmissions = [],
  locale = DEFAULT_APP_STORE_LOCALE,
  buildsTruncated = false,
  versionsTruncated = false,
} = {}) {
  const warnings = [];
  if (!RELEASE_TYPES.has(releaseType)) {
    return {
      ok: false,
      errors: [`release_type must be AFTER_APPROVAL or MANUAL (got ${JSON.stringify(releaseType)}).`],
      warnings,
      plan: null,
    };
  }

  const selected = selectBuild(builds, { buildNumber, marketingVersion });
  if (!selected.ok) {
    const extra = buildsTruncated
      ? " The build list was truncated; pass build_number if the upload is older than the fetched page."
      : "";
    return { ok: false, errors: [`${selected.reason}${extra}`], warnings, plan: null };
  }

  const build = selected.build;
  const targetVersion = marketingVersion || build.marketingVersion;
  if (!targetVersion) {
    return {
      ok: false,
      errors: ["Selected build has no preRelease marketing version. Pass the version input."],
      warnings,
      plan: null,
    };
  }

  const versionPlan = planAppStoreVersion(versions, {
    marketingVersion: targetVersion,
    releaseType,
    build,
  });
  if (versionPlan.action === "blocked") {
    return { ok: false, errors: [versionPlan.reason], warnings, plan: null };
  }
  if (versionPlan.action === "already-submitted") {
    warnings.push(
      `Version ${targetVersion} is already ${versionPlan.version.state} with build ${build.buildNumber}. No changes will be made.`
    );
    return {
      ok: true,
      errors: [],
      warnings,
      plan: {
        action: "already-submitted",
        marketingVersion: targetVersion,
        releaseType: versionPlan.version.releaseType || releaseType,
        locale,
        build: publicBuild(build),
        version: { action: "already-submitted", ...publicVersion(versionPlan.version) },
        whatsNew: { source: "none", text: null },
        reviewSubmission: { action: "skip", id: null },
        intendedMutations: [],
      },
    };
  }

  const isFirstRelease = isFirstAppStoreRelease(versions, { truncated: versionsTruncated });
  const lockedNotes = versionPlan.action === "submit-only";
  const notes = resolveWhatsNew({
    whatsNewText: lockedNotes ? "" : whatsNewText,
    metadataMarkdown: lockedNotes ? null : metadataMarkdown,
    metadataReadError: lockedNotes ? null : metadataReadError,
    existingWhatsNew: versionPlan.action === "create" ? null : existingWhatsNew,
    marketingVersion: targetVersion,
    isFirstRelease,
    locale,
  });
  if (lockedNotes && (whatsNewText || metadataMarkdown)) {
    warnings.push(
      `Version ${targetVersion} is READY_FOR_REVIEW, so What's New will not be changed.`
    );
  }
  warnings.push(...notes.warnings);
  if (!notes.ok) {
    const reason = lockedNotes
      ? `Version ${targetVersion} is READY_FOR_REVIEW and has no What's New. Move it back to Prepare for Submission to set release notes.`
      : notes.reason;
    return { ok: false, errors: [reason], warnings, plan: null };
  }

  const review = planReview({
    versionAction: versionPlan.action,
    versionId: versionPlan.version?.id || null,
    marketingVersion: targetVersion,
    openReviewSubmissions,
  });
  if (!review.ok) {
    return { ok: false, errors: [review.reason], warnings, plan: null };
  }

  const intendedMutations = [];
  if (versionPlan.action === "create") {
    intendedMutations.push({
      method: "POST",
      path: "/v1/appStoreVersions",
      purpose: `Create iOS ${targetVersion} with releaseType ${releaseType}`,
    });
  } else if (
    versionPlan.action === "reuse"
    && versionPlan.version.releaseType
    && versionPlan.version.releaseType !== releaseType
  ) {
    intendedMutations.push({
      method: "PATCH",
      path: `/v1/appStoreVersions/${versionPlan.version.id}`,
      purpose: `Set releaseType from ${versionPlan.version.releaseType} to ${releaseType}`,
    });
  }

  const canEditMetadata = versionPlan.action === "create" || versionPlan.action === "reuse";
  if (canEditMetadata && build.usesNonExemptEncryption == null) {
    intendedMutations.push({
      method: "PATCH",
      path: `/v1/builds/${build.id}`,
      purpose: "Set usesNonExemptEncryption=false (Info.plist declares exempt encryption)",
    });
  }
  if (canEditMetadata && notes.whatsNew.text && notes.whatsNew.source !== "existing") {
    intendedMutations.push({
      method: "PATCH",
      path: "/v1/appStoreVersionLocalizations",
      purpose: `Set ${locale} whatsNew from ${notes.whatsNew.source}`,
    });
  }
  if (versionPlan.action === "create" || versionPlan.version?.buildId !== build.id) {
    const versionId = versionPlan.version?.id || "{new-version-id}";
    intendedMutations.push({
      method: "PATCH",
      path: `/v1/appStoreVersions/${versionId}/relationships/build`,
      purpose: `Attach build ${build.buildNumber} (${build.id})`,
    });
  }
  intendedMutations.push(...reviewMutations(review));

  const version = versionPlan.action === "create"
    ? {
      action: "create",
      id: null,
      versionString: targetVersion,
      state: null,
      appVersionState: null,
      appStoreState: null,
      releaseType,
      buildId: null,
    }
    : { action: versionPlan.action, ...publicVersion(versionPlan.version) };

  return {
    ok: true,
    errors: [],
    warnings,
    plan: {
      action: "submit",
      marketingVersion: targetVersion,
      releaseType,
      locale,
      build: publicBuild(build),
      version,
      whatsNew: {
        source: notes.whatsNew.source,
        text: notes.whatsNew.text,
        headingVersion: notes.whatsNew.headingVersion || null,
      },
      reviewSubmission: {
        action: review.action,
        id: review.id,
        alreadyIncludesVersion: review.alreadyIncludesVersion,
      },
      intendedMutations,
    },
  };
}

export function planRelease({ versions, marketingVersion = null } = {}) {
  const ios = iosVersions(versions);
  const pending = ios.filter((version) => version.state === "PENDING_DEVELOPER_RELEASE");

  if (marketingVersion) {
    const target = ios.find((version) => version.versionString === marketingVersion);
    if (!target) {
      return {
        ok: false,
        errors: [`No iOS App Store version ${marketingVersion} was found.`],
        warnings: [],
        plan: null,
      };
    }
    if (target.state === "PENDING_DEVELOPER_RELEASE") {
      return { ok: true, errors: [], warnings: [], plan: releasePlan(target) };
    }
    if (ALREADY_RELEASING_STATES.has(target.state)) {
      return {
        ok: true,
        errors: [],
        warnings: [`Version ${marketingVersion} is ${target.state}; nothing to release.`],
        plan: {
          action: "noop",
          version: publicVersion(target),
          intendedMutations: [],
        },
      };
    }
    return {
      ok: false,
      errors: [`Version ${marketingVersion} is ${target.state || "UNKNOWN"}, not PENDING_DEVELOPER_RELEASE.`],
      warnings: [],
      plan: null,
    };
  }

  if (pending.length === 1) {
    return { ok: true, errors: [], warnings: [], plan: releasePlan(pending[0]) };
  }
  if (pending.length === 0) {
    return {
      ok: false,
      errors: [
        "No iOS version is PENDING_DEVELOPER_RELEASE. Versions created with releaseType AFTER_APPROVAL are released by Apple after approval, so this action only applies to MANUAL.",
      ],
      warnings: [],
      plan: null,
    };
  }
  return {
    ok: false,
    errors: [
      `Multiple iOS versions are PENDING_DEVELOPER_RELEASE (${pending.map((version) => version.versionString).join(", ")}). Pass the version input.`,
    ],
    warnings: [],
    plan: null,
  };
}

function releasePlan(version) {
  return {
    action: "release",
    version: publicVersion(version),
    intendedMutations: [
      {
        method: "POST",
        path: "/v1/appStoreVersionReleaseRequests",
        purpose: `Release iOS ${version.versionString} (${version.id})`,
      },
    ],
  };
}

export function buildCheckReport({
  app,
  builds,
  versions,
  buildsTruncated = false,
  versionsTruncated = false,
}) {
  const sortedBuilds = [...(builds || [])].sort(compareBuildsDesc);
  const sortedVersions = iosVersions(versions).sort((a, b) => {
    const date = String(b.createdDate || "").localeCompare(String(a.createdDate || ""));
    if (date !== 0) return date;
    return String(b.versionString).localeCompare(String(a.versionString), undefined, { numeric: true });
  });
  return {
    app: {
      id: app?.id || "",
      name: app?.name || "",
      bundleId: app?.bundleId || "",
    },
    builds: sortedBuilds.map((build) => ({
      id: build.id,
      marketingVersion: build.marketingVersion || null,
      buildNumber: build.buildNumber,
      processingState: build.processingState,
      uploadedDate: build.uploadedDate || null,
      expired: Boolean(build.expired),
      buildAudienceType: build.buildAudienceType || null,
    })),
    versions: sortedVersions.map((version) => ({
      id: version.id,
      versionString: version.versionString,
      state: version.state || null,
      appVersionState: version.appVersionState || null,
      appStoreState: version.appStoreState || null,
      releaseType: version.releaseType || null,
      createdDate: version.createdDate || null,
      buildId: version.buildId || null,
    })),
    buildsTruncated: Boolean(buildsTruncated),
    versionsTruncated: Boolean(versionsTruncated),
  };
}

function formatState(version) {
  if (
    version.appVersionState
    && version.appStoreState
    && version.appVersionState !== version.appStoreState
  ) {
    return `${version.appVersionState} (appStoreState ${version.appStoreState})`;
  }
  return version.state || "?";
}

export function formatCheckReport(report) {
  const lines = [
    `App: ${report.app.name || "(unknown name)"}`,
    `Bundle ID: ${report.app.bundleId || "(unknown)"}`,
    `App ID: ${report.app.id}`,
    "",
    "TestFlight builds (newest first):",
  ];
  if (report.builds.length === 0) {
    lines.push("  (none)");
  } else {
    for (const build of report.builds) {
      lines.push(
        `  version=${build.marketingVersion || "?"} buildNumber=${build.buildNumber} processingState=${build.processingState || "?"} uploadedDate=${build.uploadedDate || "?"}`
      );
    }
  }
  if (report.buildsTruncated) {
    lines.push("  (list truncated; older builds were not fetched)");
  }
  lines.push("", "iOS App Store versions:");
  if (report.versions.length === 0) {
    lines.push("  (none)");
  } else {
    for (const version of report.versions) {
      lines.push(
        `  version=${version.versionString} state=${formatState(version)} releaseType=${version.releaseType || "?"} buildId=${version.buildId || "none"}`
      );
    }
  }
  if (report.versionsTruncated) {
    lines.push("  (list truncated; older versions were not fetched)");
  }
  return lines.join("\n");
}

/** Apple counts Unicode scalar values, not UTF-16 code units. */
export function characterCount(value) {
  return [...String(value ?? "")].length;
}

function headingLevel(line) {
  const match = String(line).match(/^(#{1,6})\s/);
  return match ? match[1].length : 0;
}

function findLocaleHeading(markdown, headingRe, locale) {
  const source = String(markdown ?? "");
  const flags = headingRe.flags.includes("g") ? headingRe.flags : `${headingRe.flags}g`;
  const scanner = new RegExp(headingRe.source, flags);
  for (const match of source.matchAll(scanner)) {
    if (headingMatchesLocale(match[0], locale)) return match;
  }
  return null;
}

/**
 * First fenced block after a heading, stopping at the next heading of the
 * same or higher level so a later section cannot donate its fence.
 */
function firstFenceAfter(markdown, headingRe, locale = DEFAULT_APP_STORE_LOCALE) {
  const source = String(markdown ?? "");
  const match = findLocaleHeading(source, headingRe, locale);
  if (!match) return { foundHeading: false, text: null, reason: "heading not found" };
  const startLevel = headingLevel(match[0]) || 2;
  const rest = source.slice((match.index ?? 0) + match[0].length);
  const lines = rest.split(/\r?\n/);
  let openLength = 0;
  const bodyLines = [];
  let started = false;

  for (const line of lines) {
    const level = headingLevel(line);
    if (!started && level > 0 && level <= startLevel) {
      return { foundHeading: true, text: null, reason: "heading has no fenced code block" };
    }
    const fence = line.match(FENCE_LINE_RE);
    if (!started) {
      if (fence && fence[1][0] === "`") {
        started = true;
        openLength = fence[1].length;
      }
      continue;
    }
    if (fence && fence[1][0] === "`" && fence[1].length >= openLength && fence[2].trim() === "") {
      const body = bodyLines.join("\n").replace(/^\n/, "").replace(/\s+$/, "");
      return { foundHeading: true, text: body, reason: body ? null : "fenced code block is empty" };
    }
    if (level > 0 && level <= startLevel) {
      return { foundHeading: true, text: null, reason: "fenced code block is not closed" };
    }
    bodyLines.push(line);
  }
  if (started) return { foundHeading: true, text: null, reason: "fenced code block is not closed" };
  return { foundHeading: true, text: null, reason: "heading has no fenced code block" };
}

function requireFence(markdown, headingRe, label, locale = DEFAULT_APP_STORE_LOCALE) {
  const parsed = firstFenceAfter(markdown, headingRe, locale);
  const localeBit = locale && locale !== DEFAULT_APP_STORE_LOCALE ? ` (${locale})` : "";
  if (!parsed.foundHeading) {
    return { text: null, error: `APP_STORE_METADATA.md is missing the ${label}${localeBit} heading.` };
  }
  if (parsed.reason) {
    return { text: null, error: `APP_STORE_METADATA.md ${label}${localeBit}: ${parsed.reason}.` };
  }
  return { text: parsed.text, error: null };
}

function localeFieldHeading(label, locale) {
  const escaped = String(locale).replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  if (label === "Name" || label === "Subtitle" || label === "Keywords") {
    return new RegExp(`^###\\s+${label}\\s+\\(${escaped}\\)\\s*$`, "m");
  }
  return new RegExp(`^##\\s+${label}\\s+\\(${escaped}\\)\\s*$`, "im");
}

function localeSectionSlice(markdown, locale) {
  const source = String(markdown ?? "");
  const escaped = String(locale).replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  const headingRe = new RegExp(`^###\\s+${escaped}\\s*$`, "m");
  const match = headingRe.exec(source);
  if (!match) return null;
  const start = (match.index ?? 0) + match[0].length;
  const rest = source.slice(start);
  const next = rest.search(/^###\s+[A-Za-z]{2,3}(?:-[A-Za-z0-9]{2,8})*\s*$/m);
  return next === -1 ? rest : rest.slice(0, next);
}

/**
 * What's New for one locale during sync/submit.
 * A custom override applies only to the primary locale so locale=all
 * does not copy one language's notes onto every storefront.
 * First App Store versions have no What's New field.
 */
export function resolveLocaleWhatsNew({
  parsedWhatsNew = null,
  overrideText = "",
  locale,
  primaryLocale,
  includeWhatsNew = true,
} = {}) {
  if (!includeWhatsNew) return null;
  const override = String(overrideText ?? "").trim();
  if (
    override
    && String(locale ?? "").toLowerCase() === String(primaryLocale ?? "").toLowerCase()
  ) {
    return override;
  }
  return parsedWhatsNew ?? null;
}

export function validateMetadataLimits(fields = {}) {
  const errors = [];
  for (const [field, limit] of Object.entries(METADATA_LIMITS)) {
    if (!Object.prototype.hasOwnProperty.call(fields, field)) continue;
    const value = fields[field];
    if (value == null || value === "") continue;
    const count = characterCount(value);
    if (count > limit) {
      errors.push(`${field} is ${count} characters (Apple's limit is ${limit}).`);
    }
  }
  return errors;
}

export function validateMetadataLocales(markdown, {
  locale = DEFAULT_APP_STORE_LOCALE,
  marketingVersion = null,
} = {}) {
  const locales = resolveMetadataLocales(markdown, locale);
  const results = [];
  const errors = [];
  for (const item of locales) {
    try {
      const parsed = parseAppStoreMetadata(markdown, { marketingVersion, locale: item });
      if (!parsed.ok) {
        errors.push(...parsed.errors.map((error) => `${item}: ${error}`));
      }
      results.push({ locale: item, ...parsed });
    } catch (err) {
      const message = err?.message || String(err);
      errors.push(message);
      results.push({ locale: item, ok: false, errors: [message], fields: null });
    }
  }
  return {
    ok: errors.length === 0,
    errors,
    locales,
    results,
  };
}

/**
 * Deterministic parse of the Carbide listing fields in APP_STORE_METADATA.md.
 * What's New still comes from parseWhatsNew so versioned headings stay intact.
 */
export function parseAppStoreMetadata(markdown, { marketingVersion = null, locale = DEFAULT_APP_STORE_LOCALE } = {}) {
  const source = String(markdown ?? "");
  const errors = [];
  if (!source.trim()) {
    return { ok: false, errors: ["APP_STORE_METADATA.md is empty."], fields: null };
  }

  const requestedLocale = String(locale || DEFAULT_APP_STORE_LOCALE).trim() || DEFAULT_APP_STORE_LOCALE;
  if (requestedLocale.toLowerCase() === "all") {
    throw new Error("parseAppStoreMetadata requires a single locale. Use resolveMetadataLocales for all.");
  }
  const resolvedLocale = requestedLocale.toLowerCase() === DEFAULT_APP_STORE_LOCALE.toLowerCase()
    ? DEFAULT_APP_STORE_LOCALE
    : requireConfiguredLocale(source, requestedLocale);
  const localized = resolvedLocale !== DEFAULT_APP_STORE_LOCALE;
  const section = localized ? localeSectionSlice(source, resolvedLocale) : null;

  const name = localized
    ? requireFence(source, localeFieldHeading("Name", resolvedLocale), "Name", resolvedLocale)
    : requireFence(source, /^###\s+Name\b.*$/m, "Name", resolvedLocale);
  const subtitle = localized
    ? requireFence(source, localeFieldHeading("Subtitle", resolvedLocale), "Subtitle", resolvedLocale)
    : requireFence(source, /^###\s+Subtitle\b.*$/m, "Subtitle", resolvedLocale);
  const keywords = localized
    ? requireFence(source, localeFieldHeading("Keywords", resolvedLocale), "Keywords", resolvedLocale)
    : requireFence(source, /^###\s+Keywords\b.*$/m, "Keywords", resolvedLocale);
  const promotionalText = localized
    ? requireFence(source, localeFieldHeading("Promotional text", resolvedLocale), "Promotional text", resolvedLocale)
    : requireFence(source, /^##\s+Promotional text\b.*$/im, "Promotional text", resolvedLocale);
  const description = localized
    ? requireFence(source, localeFieldHeading("Description", resolvedLocale), "Description", resolvedLocale)
    : requireFence(source, /^##\s+Description\b.*$/im, "Description", resolvedLocale);

  if (localized && section) {
    const nested = [
      ["Name", /^###\s+Name\b.*$/m, name],
      ["Subtitle", /^###\s+Subtitle\b.*$/m, subtitle],
      ["Keywords", /^###\s+Keywords\b.*$/m, keywords],
      ["Promotional text", /^##\s+Promotional text\b.*$/im, promotionalText],
      ["Description", /^##\s+Description\b.*$/im, description],
    ];
    for (const [label, headingRe, current] of nested) {
      if (current.text) continue;
      const parsed = requireFence(section, headingRe, label, DEFAULT_APP_STORE_LOCALE);
      if (parsed.text) {
        current.text = parsed.text;
        current.error = null;
      }
    }
  }

  const supportUrl = requireFence(source, /^Support URL:\s*$/m, "Support URL");
  const marketingUrl = requireFence(source, /^Marketing URL\b.*$/m, "Marketing URL");
  const privacyPolicyUrl = requireFence(source, /^Privacy Policy URL\b.*$/m, "Privacy Policy URL");

  const required = [
    name, subtitle, keywords, promotionalText, description,
    supportUrl, marketingUrl, privacyPolicyUrl,
  ];
  if (localized) {
    const missing = required.filter((item) => item.error).map((item) => item.error);
    if (missing.length > 0) {
      throw new Error(
        `${missing.join(" ")} Locale ${resolvedLocale} is incomplete. Refusing to fall back to ${DEFAULT_APP_STORE_LOCALE}.`
      );
    }
  } else {
    for (const item of required) {
      if (item.error) errors.push(item.error);
    }
  }

  let whatsNew = null;
  let headingVersion = null;
  if (marketingVersion) {
    const parsed = parseWhatsNew(source, { marketingVersion, locale: resolvedLocale });
    headingVersion = parsed.headingVersion;
    if (parsed.text) whatsNew = parsed.text;
    else if (parsed.matched || marketingVersion) {
      // Missing notes for this version are reported by the caller when required.
      if (parsed.matched) errors.push(parsed.reason);
    }
  }

  const fields = {
    name: name.text,
    subtitle: subtitle.text,
    keywords: keywords.text,
    promotionalText: promotionalText.text,
    description: description.text,
    supportUrl: supportUrl.text,
    marketingUrl: marketingUrl.text,
    privacyPolicyUrl: privacyPolicyUrl.text,
    whatsNew,
    headingVersion,
  };

  errors.push(...validateMetadataLimits(fields));
  if (errors.length > 0) {
    return { ok: false, errors, fields };
  }
  return { ok: true, errors: [], fields };
}

function normalizeField(value) {
  if (value == null) return "";
  return String(value);
}

function diffFields(desired, current, keys) {
  const changes = [];
  const unchanged = [];
  for (const key of keys) {
    if (!Object.prototype.hasOwnProperty.call(desired, key)) continue;
    const next = desired[key];
    if (next == null) continue;
    const prev = current ? current[key] : undefined;
    if (current && normalizeField(prev) === normalizeField(next)) {
      unchanged.push(key);
    } else {
      changes.push({
        field: key,
        from: current ? (prev ?? null) : null,
        to: next,
      });
    }
  }
  return { changes, unchanged };
}

export function appInfoState(resource) {
  const attributes = resource?.attributes || {};
  return attributes.state || attributes.appStoreState || "";
}

export function selectEditableAppInfo(appInfos = []) {
  const list = Array.isArray(appInfos) ? appInfos : [];
  const editable = list.filter((info) => EDITABLE_STATES.has(appInfoState(info)));
  if (editable.length === 1) {
    return { ok: true, appInfo: editable[0], reason: null };
  }
  if (editable.length > 1) {
    return {
      ok: false,
      appInfo: null,
      reason: `Multiple editable appInfos (${editable.map((info) => info.id).join(", ")}). Resolve them in App Store Connect.`,
    };
  }
  const states = list.map((info) => `${info.id || "?"}:${appInfoState(info) || "UNKNOWN"}`).join(", ") || "none";
  return {
    ok: false,
    appInfo: null,
    reason: `No editable appInfo is available (found ${states}). Create or reopen the next App Store version first.`,
  };
}

export function findLocalization(localizations, locale) {
  const list = Array.isArray(localizations) ? localizations : [];
  const wanted = String(locale ?? "").trim().toLowerCase();
  if (!wanted) return null;
  return list.find((item) => String(item.attributes?.locale ?? "").trim().toLowerCase() === wanted)
    || null;
}

function localizationErrorText(err) {
  if (!err) return "";
  const errors = err.body?.errors;
  if (Array.isArray(errors) && errors.length > 0) {
    return errors
      .map((item) => [item?.code, item?.title, item?.detail].filter(Boolean).join(" "))
      .filter(Boolean)
      .join(" ");
  }
  return String(err.message || err);
}

/**
 * App Store Connect returns 409 ENTITY_ERROR.ATTRIBUTE.INVALID.DUPLICATE when a
 * locale already exists. Other 409s (state conflicts, relationship errors) must
 * still fail the sync.
 */
export function isDuplicateLocaleConflict(err) {
  if (err?.status !== 409) return false;
  const text = localizationErrorText(err);
  if (/\bENTITY_ERROR\.ATTRIBUTE\.INVALID\.DUPLICATE\b/i.test(text)) return true;
  if (/\bduplicate\b/i.test(text) && /\blocale\b/i.test(text)) return true;
  return /\blocale\b[\s\S]{0,80}\balready exists\b/i.test(text)
    || /\balready exists\b[\s\S]{0,80}\blocale\b/i.test(text);
}

export function localizationAttributes(resource, keys) {
  const attributes = resource?.attributes || {};
  const out = {};
  for (const key of keys) out[key] = attributes[key] ?? null;
  return out;
}

/**
 * Dry-run / apply plan for appInfoLocalizations + appStoreVersionLocalizations.
 * currentAppInfo / currentVersion are attribute bags, or null when missing.
 */
export function planMetadataSync({
  desired,
  currentAppInfo = null,
  currentVersion = null,
  locale = "en-US",
  includeWhatsNew = true,
} = {}) {
  if (!desired) {
    return { ok: false, errors: ["Metadata fields are missing."], plan: null };
  }
  const limitErrors = validateMetadataLimits(desired);
  if (limitErrors.length > 0) {
    return { ok: false, errors: limitErrors, plan: null };
  }

  const appInfoDesired = {
    name: desired.name,
    subtitle: desired.subtitle,
    privacyPolicyUrl: desired.privacyPolicyUrl,
  };
  const versionDesired = {
    description: desired.description,
    keywords: desired.keywords,
    promotionalText: desired.promotionalText,
    supportUrl: desired.supportUrl,
    marketingUrl: desired.marketingUrl,
  };
  if (includeWhatsNew && desired.whatsNew) {
    versionDesired.whatsNew = desired.whatsNew;
  }

  const appInfo = diffFields(appInfoDesired, currentAppInfo, APP_INFO_FIELDS);
  const version = diffFields(versionDesired, currentVersion, VERSION_LOCALIZATION_FIELDS);
  const intendedMutations = [];

  if (!currentAppInfo) {
    intendedMutations.push({
      method: "POST",
      path: "/v1/appInfoLocalizations",
      purpose: `Create ${locale} appInfoLocalization`,
      fields: appInfo.changes.map((change) => change.field),
    });
  } else if (appInfo.changes.length > 0) {
    intendedMutations.push({
      method: "PATCH",
      path: "/v1/appInfoLocalizations/{id}",
      purpose: `Update ${locale} appInfoLocalization (${appInfo.changes.map((change) => change.field).join(", ")})`,
      fields: appInfo.changes.map((change) => change.field),
    });
  }

  if (!currentVersion) {
    intendedMutations.push({
      method: "POST",
      path: "/v1/appStoreVersionLocalizations",
      purpose: `Create ${locale} appStoreVersionLocalization`,
      fields: version.changes.map((change) => change.field),
    });
  } else if (version.changes.length > 0) {
    intendedMutations.push({
      method: "PATCH",
      path: "/v1/appStoreVersionLocalizations/{id}",
      purpose: `Update ${locale} appStoreVersionLocalization (${version.changes.map((change) => change.field).join(", ")})`,
      fields: version.changes.map((change) => change.field),
    });
  }

  return {
    ok: true,
    errors: [],
    plan: {
      locale,
      appInfo: {
        action: !currentAppInfo ? "create" : (appInfo.changes.length ? "update" : "unchanged"),
        changes: appInfo.changes,
        unchanged: appInfo.unchanged,
      },
      versionLocalization: {
        action: !currentVersion ? "create" : (version.changes.length ? "update" : "unchanged"),
        changes: version.changes,
        unchanged: version.unchanged,
      },
      intendedMutations,
    },
  };
}

export function formatMetadataPlan(plan) {
  const lines = [`Metadata sync (${plan.locale}):`];
  lines.push(`  appInfoLocalization: ${plan.appInfo.action}`);
  for (const change of plan.appInfo.changes) {
    lines.push(`    ${change.field}: ${JSON.stringify(change.from)} -> ${JSON.stringify(change.to)}`);
  }
  lines.push(`  appStoreVersionLocalization: ${plan.versionLocalization.action}`);
  for (const change of plan.versionLocalization.changes) {
    const preview = String(change.to ?? "");
    const shown = preview.length > 80 ? `${preview.slice(0, 77)}...` : preview;
    lines.push(`    ${change.field}: ${JSON.stringify(change.from)} -> ${JSON.stringify(shown)}`);
  }
  if (plan.intendedMutations.length === 0) {
    lines.push("  (no metadata writes)");
  } else {
    for (const mutation of plan.intendedMutations) {
      lines.push(`  ${mutation.method} ${mutation.path} — ${mutation.purpose}`);
    }
  }
  return lines.join("\n");
}

export function md5Hex(buffer) {
  return crypto.createHash("md5").update(buffer).digest("hex");
}

export function readPngDimensions(buffer) {
  const bytes = Buffer.isBuffer(buffer) ? buffer : Buffer.from(buffer);
  if (bytes.length < 24 || !bytes.subarray(0, 8).equals(PNG_SIGNATURE)) {
    throw new Error("File is not a PNG (missing PNG signature).");
  }
  if (bytes.toString("ascii", 12, 16) !== "IHDR") {
    throw new Error("PNG is missing an IHDR header.");
  }
  const width = bytes.readUInt32BE(16);
  const height = bytes.readUInt32BE(20);
  if (width <= 0 || height <= 0) {
    throw new Error(`PNG IHDR has invalid dimensions ${width}x${height}.`);
  }
  return { width, height };
}

export function readPngColorType(buffer) {
  const bytes = Buffer.isBuffer(buffer) ? buffer : Buffer.from(buffer);
  if (bytes.length < 26 || !bytes.subarray(0, 8).equals(PNG_SIGNATURE)) {
    throw new Error("File is not a PNG (missing PNG signature).");
  }
  if (bytes.toString("ascii", 12, 16) !== "IHDR") {
    throw new Error("PNG is missing an IHDR header.");
  }
  return bytes[25];
}

/** True when the PNG stores transparency (RGBA/grayscale-alpha or a tRNS chunk). */
export function pngHasAlphaChannel(buffer) {
  const colorType = readPngColorType(buffer);
  if (colorType === 4 || colorType === 6) return true;
  let offset = 8;
  while (offset + 12 <= buffer.length) {
    const length = buffer.readUInt32BE(offset);
    const type = buffer.toString("ascii", offset + 4, offset + 8);
    if (type === "tRNS") return true;
    if (type === "IEND") break;
    offset += 12 + length;
  }
  return false;
}

export function validateWatchScreenshotPng(buffer, fileName = "screenshot") {
  const errors = [];
  const bytes = Buffer.isBuffer(buffer) ? buffer : Buffer.from(buffer);
  if (bytes.length === 0) {
    return [`${fileName} is empty.`];
  }
  let size;
  try {
    size = readPngDimensions(bytes);
  } catch (err) {
    return [`${fileName}: ${err.message}`];
  }
  if (!isWatchScreenshotSize(size.width, size.height)) {
    errors.push(
      `${fileName} is ${size.width}x${size.height}; Apple Watch Ultra screenshots must be 410x502 or 422x514.`
    );
  }
  try {
    if (pngHasAlphaChannel(bytes)) {
      errors.push(`${fileName} has an alpha channel; Apple Watch Ultra screenshots must be opaque PNGs.`);
    }
  } catch (err) {
    errors.push(`${fileName}: ${err.message}`);
  }
  return errors;
}

export function watchScreenshotDirectory(iphoneScreenshotDirectory) {
  return path.join(iphoneScreenshotDirectory, WATCH_SCREENSHOT_SUBDIR);
}

export function resolveScreenshotDisplayType(width, height, requested = "AUTO") {
  const wanted = String(requested || "AUTO").trim() || "AUTO";
  if (wanted !== "AUTO") {
    if (!Object.prototype.hasOwnProperty.call(SCREENSHOT_DISPLAY_SIZES, wanted) && !/^APP_[A-Z0-9_]+$/.test(wanted)) {
      throw new Error(
        `screenshot_display_type ${JSON.stringify(wanted)} is not a known App Store Connect display type.`
      );
    }
    return wanted;
  }
  for (const [displayType, sizes] of Object.entries(SCREENSHOT_DISPLAY_SIZES)) {
    if (sizes.some(([w, h]) => w === width && h === height)) return displayType;
  }
  throw new Error(
    `Cannot auto-detect screenshot display type for ${width}x${height}. Use 1320x2868 or 1290x2796 (APP_IPHONE_67) or 1284x2778 (APP_IPHONE_65), or pass screenshot_display_type.`
  );
}

function listPngNames(dir) {
  return fs.readdirSync(dir)
    .filter((name) => name.toLowerCase().endsWith(".png") && !name.startsWith("."))
    .sort((a, b) => a.localeCompare(b, "en"));
}

/** Find PNGs in dir, or in a single nested artifact folder. Sorted alphabetically. */
export function discoverScreenshots(dir) {
  if (!dir) {
    return { ok: false, errors: ["screenshots_dir is empty."], directory: null, files: [] };
  }
  if (!fs.existsSync(dir) || !fs.statSync(dir).isDirectory()) {
    return { ok: false, errors: [`Screenshot directory not found: ${dir}`], directory: dir, files: [] };
  }
  let directory = dir;
  let names = listPngNames(directory);
  if (names.length === 0) {
    const nested = fs.readdirSync(directory)
      .map((name) => path.join(directory, name))
      .filter((candidate) => fs.statSync(candidate).isDirectory());
    const withPngs = nested.filter((candidate) => listPngNames(candidate).length > 0);
    if (withPngs.length === 1) {
      directory = withPngs[0];
      names = listPngNames(directory);
    }
  }
  if (names.length === 0) {
    return { ok: false, errors: [`No .png screenshots found in ${dir}.`], directory, files: [] };
  }
  if (names.length > MAX_SCREENSHOTS) {
    return {
      ok: false,
      errors: [`${names.length} screenshots found; Apple allows at most ${MAX_SCREENSHOTS} per display type.`],
      directory,
      files: [],
    };
  }
  return {
    ok: true,
    errors: [],
    directory,
    files: names.map((fileName) => path.join(directory, fileName)),
  };
}

export function planScreenshotSync({
  directory,
  displayType = "AUTO",
} = {}) {
  const discovered = discoverScreenshots(directory);
  if (!discovered.ok) {
    return { ok: false, errors: discovered.errors, plan: null };
  }

  const errors = [];
  const shots = [];
  let resolvedType = null;

  for (const filePath of discovered.files) {
    const fileName = path.basename(filePath);
    let buffer;
    try {
      buffer = fs.readFileSync(filePath);
    } catch (err) {
      errors.push(`Cannot read ${fileName}: ${err.message}`);
      continue;
    }
    if (buffer.length === 0) {
      errors.push(`${fileName} is empty.`);
      continue;
    }
    let size;
    try {
      size = readPngDimensions(buffer);
    } catch (err) {
      errors.push(`${fileName}: ${err.message}`);
      continue;
    }
    let typeForFile;
    try {
      typeForFile = resolveScreenshotDisplayType(size.width, size.height, displayType);
    } catch (err) {
      errors.push(`${fileName}: ${err.message}`);
      continue;
    }
    if (!resolvedType) resolvedType = typeForFile;
    else if (resolvedType !== typeForFile) {
      errors.push(
        `${fileName} maps to ${typeForFile}, but earlier screenshots map to ${resolvedType}.`
      );
    }
    shots.push({
      fileName,
      filePath,
      fileSize: buffer.length,
      width: size.width,
      height: size.height,
      checksum: md5Hex(buffer),
      displayType: typeForFile,
    });
  }

  if (errors.length > 0) {
    return { ok: false, errors, plan: null };
  }

  const intendedMutations = [
    {
      method: "POST",
      path: "/v1/appScreenshotSets",
      purpose: `Find or create ${resolvedType} screenshot set`,
    },
    {
      method: "DELETE",
      path: "/v1/appScreenshots/{id}",
      purpose: "Delete existing screenshots in that set",
    },
  ];
  for (const shot of shots) {
    intendedMutations.push({
      method: "POST",
      path: "/v1/appScreenshots",
      purpose: `Reserve ${shot.fileName} (${shot.fileSize} bytes)`,
    });
    intendedMutations.push({
      method: "PUT",
      path: "{uploadOperations.url}",
      purpose: `Upload ${shot.fileName} chunks with Apple's requestHeaders`,
    });
    intendedMutations.push({
      method: "PATCH",
      path: "/v1/appScreenshots/{id}",
      purpose: `Commit ${shot.fileName} uploaded=true checksum=${shot.checksum}`,
    });
  }

  return {
    ok: true,
    errors: [],
    plan: {
      directory: discovered.directory,
      displayType: resolvedType,
      screenshots: shots,
      intendedMutations,
    },
  };
}

function buildScreenshotPlanFromShots({ directory, displayType, shots }) {
  const intendedMutations = [
    {
      method: "POST",
      path: "/v1/appScreenshotSets",
      purpose: `Find or create ${displayType} screenshot set`,
    },
    {
      method: "DELETE",
      path: "/v1/appScreenshots/{id}",
      purpose: "Delete existing screenshots in that set",
    },
  ];
  for (const shot of shots) {
    intendedMutations.push({
      method: "POST",
      path: "/v1/appScreenshots",
      purpose: `Reserve ${shot.fileName} (${shot.fileSize} bytes)`,
    });
    intendedMutations.push({
      method: "PUT",
      path: "{uploadOperations.url}",
      purpose: `Upload ${shot.fileName} chunks with Apple's requestHeaders`,
    });
    intendedMutations.push({
      method: "PATCH",
      path: "/v1/appScreenshots/{id}",
      purpose: `Commit ${shot.fileName} uploaded=true checksum=${shot.checksum}`,
    });
  }
  return {
    directory,
    displayType,
    screenshots: shots,
    intendedMutations,
  };
}

/**
 * Plan Apple Watch Ultra (APP_WATCH_ULTRA, 410x502 or 422x514) screenshot upload from
 * `<resolved-iPhone-screenshot-directory>/watch/`. Missing or empty watch/ is skipped.
 */
export function planWatchScreenshotSync({
  directory,
  iphoneDirectory = null,
} = {}) {
  let resolvedIphoneDirectory = iphoneDirectory;
  if (!resolvedIphoneDirectory) {
    const iphoneDiscovered = discoverScreenshots(directory);
    if (!iphoneDiscovered.ok) {
      return { ok: false, errors: iphoneDiscovered.errors, plan: null, skipped: false };
    }
    resolvedIphoneDirectory = iphoneDiscovered.directory;
  }
  const watchDir = watchScreenshotDirectory(resolvedIphoneDirectory);
  if (!fs.existsSync(watchDir) || !fs.statSync(watchDir).isDirectory()) {
    return {
      ok: true,
      skipped: true,
      skipReason: `Watch screenshot directory not found (${watchDir}); skipping Apple Watch upload.`,
      errors: [],
      plan: null,
    };
  }
  const names = listPngNames(watchDir);
  if (names.length === 0) {
    return {
      ok: true,
      skipped: true,
      skipReason: `No watch screenshots in ${watchDir}; skipping Apple Watch upload.`,
      errors: [],
      plan: null,
    };
  }
  if (names.length > MAX_SCREENSHOTS) {
    return {
      ok: false,
      skipped: false,
      errors: [
        `${names.length} watch screenshots found; Apple allows at most ${MAX_SCREENSHOTS} per display type.`,
      ],
      plan: null,
    };
  }

  const errors = [];
  const shots = [];
  for (const fileName of names) {
    const filePath = path.join(watchDir, fileName);
    let buffer;
    try {
      buffer = fs.readFileSync(filePath);
    } catch (err) {
      errors.push(`Cannot read ${fileName}: ${err.message}`);
      continue;
    }
    const fileErrors = validateWatchScreenshotPng(buffer, fileName);
    if (fileErrors.length > 0) {
      errors.push(...fileErrors);
      continue;
    }
    const size = readPngDimensions(buffer);
    shots.push({
      fileName,
      filePath,
      fileSize: buffer.length,
      width: size.width,
      height: size.height,
      checksum: md5Hex(buffer),
      displayType: WATCH_SCREENSHOT_DISPLAY_TYPE,
    });
  }
  if (errors.length > 0) {
    return { ok: false, skipped: false, errors, plan: null };
  }

  return {
    ok: true,
    skipped: false,
    skipReason: null,
    errors: [],
    plan: buildScreenshotPlanFromShots({
      directory: watchDir,
      displayType: WATCH_SCREENSHOT_DISPLAY_TYPE,
      shots,
    }),
  };
}

export function formatScreenshotPlan(plan) {
  const lines = [
    `Screenshot sync: ${plan.screenshots.length} file(s) -> ${plan.displayType}`,
    `Directory: ${plan.directory}`,
  ];
  plan.screenshots.forEach((shot, index) => {
    lines.push(
      `  ${index + 1}. ${shot.fileName} ${shot.width}x${shot.height} ${shot.fileSize} bytes md5=${shot.checksum}`
    );
  });
  for (const mutation of plan.intendedMutations) {
    lines.push(`  ${mutation.method} ${mutation.path} — ${mutation.purpose}`);
  }
  return lines.join("\n");
}

export function selectSyncVersion(versions, marketingVersion = null) {
  const ios = (versions || []).filter((version) => !version.platform || version.platform === "IOS");
  if (marketingVersion) {
    const match = ios.find((version) => version.versionString === marketingVersion);
    if (!match) {
      return {
        ok: false,
        version: null,
        reason: `No iOS App Store version ${marketingVersion} was found. Create it with submit, or open it in App Store Connect, before syncing metadata.`,
      };
    }
    if (!EDITABLE_STATES.has(match.state)) {
      return {
        ok: false,
        version: null,
        reason: `Version ${marketingVersion} is ${match.state || "UNKNOWN"} and cannot be edited.`,
      };
    }
    return { ok: true, version: match, reason: null };
  }
  const editable = ios.filter((version) => EDITABLE_STATES.has(version.state));
  if (editable.length === 1) return { ok: true, version: editable[0], reason: null };
  if (editable.length === 0) {
    return {
      ok: false,
      version: null,
      reason: "No editable iOS App Store version is open. Pass the version input after creating 1.1.",
    };
  }
  return {
    ok: false,
    version: null,
    reason: `Multiple editable iOS versions (${editable.map((version) => version.versionString).join(", ")}). Pass the version input.`,
  };
}

/**
 * Apple processes a committed screenshot asynchronously.
 * COMPLETE is the only success state. FAILED is terminal.
 */
export function interpretScreenshotDeliveryState(attributes = {}) {
  const delivery = attributes.assetDeliveryState || {};
  const state = delivery.state || "";
  const errors = Array.isArray(delivery.errors) ? delivery.errors : [];
  const detail = errors
    .map((error) => error?.description || error?.code || "")
    .filter(Boolean)
    .join("; ");
  if (state === "COMPLETE") {
    return { done: true, ok: true, state, reason: null };
  }
  if (state === "FAILED") {
    return {
      done: true,
      ok: false,
      state,
      reason: detail || "App Store Connect failed to process the screenshot.",
    };
  }
  return { done: false, ok: false, state: state || "UNKNOWN", reason: null };
}
