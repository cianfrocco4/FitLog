/**
 * Pure planning for the App Store Connect release workflow.
 * No network and no secrets. scripts/asc-release/run.mjs performs the writes.
 */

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
const ACTIONS = new Set(["check", "submit", "release"]);
const WHATS_NEW_LIMIT = 4000;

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
  const action = String(env.ASC_ACTION || "").trim().toLowerCase();
  if (!ACTIONS.has(action)) {
    throw new Error(
      `Action must be check, submit, or release (got ${action ? JSON.stringify(action) : "empty"}).`
    );
  }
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
  const locale = String(env.ASC_LOCALE || "en-US").trim() || "en-US";
  if (!/^[A-Za-z]{2,3}(?:-[A-Za-z0-9]{2,8})*$/.test(locale)) {
    throw new Error(
      `locale ${JSON.stringify(locale)} is not a valid App Store locale (example: en-US).`
    );
  }
  const dryRun = parseDryRun(env.ASC_DRY_RUN);
  if ((action === "submit" || action === "release") && dryRun === null) {
    throw new Error(
      "Refusing to submit or release because ASC_DRY_RUN is unset. Set ASC_DRY_RUN=1 to validate, or ASC_DRY_RUN=0 to mutate App Store Connect."
    );
  }
  const metadataPath = String(env.ASC_METADATA_PATH || "APP_STORE_METADATA.md").trim() || "APP_STORE_METADATA.md";
  return {
    action,
    version: blankToNull(env.ASC_VERSION),
    buildNumber: blankToNull(env.ASC_BUILD_NUMBER),
    releaseType,
    whatsNew,
    locale,
    dryRun: dryRun === true,
    metadataPath: path.isAbsolute(metadataPath) ? metadataPath : path.join(cwd, metadataPath),
  };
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
const WHATS_NEW_HEADING_LINE_RE = new RegExp(WHATS_NEW_HEADING_SOURCE, "i");
const FENCE_LINE_RE = /^ {0,3}(`{3,}|~{3,})(.*)$/;

function hasUnclosedFence(lines, startIndex) {
  let openFence = null;
  for (let i = startIndex; i < lines.length; i += 1) {
    const fence = lines[i].match(FENCE_LINE_RE);
    if (!fence) continue;
    const marker = fence[1];
    const info = fence[2];
    if (!openFence) {
      openFence = { char: marker[0], length: marker.length };
    } else if (
      marker[0] === openFence.char
      && marker.length >= openFence.length
      && info.trim() === ""
    ) {
      openFence = null;
    }
  }
  return openFence !== null;
}

/** Extract the first backtick fenced block after a What's New heading. */
function parseWhatsNewSection(rest) {
  const lines = rest.split(/\r?\n/);
  let openFence = null;
  let bodyLines = null;
  let sawHeading = false;
  let sawFenceAfterHeading = false;

  for (let i = 0; i < lines.length; i += 1) {
    const line = lines[i];
    const fence = line.match(FENCE_LINE_RE);
    if (fence) {
      const marker = fence[1];
      const info = fence[2];
      if (!openFence) {
        openFence = { char: marker[0], length: marker.length };
        if (marker[0] === "`") {
          bodyLines = [];
          sawHeading = false;
          sawFenceAfterHeading = false;
        }
        continue;
      }
      const closes = marker[0] === openFence.char
        && marker.length >= openFence.length
        && info.trim() === "";
      if (closes) {
        const closedBacktick = openFence.char === "`";
        openFence = null;
        if (closedBacktick) {
          if (sawFenceAfterHeading || (sawHeading && hasUnclosedFence(lines, i + 1))) {
            return { hasFence: true, unclosed: true, body: null };
          }
          const body = bodyLines.join("\n").replace(/^\n/, "").replace(/\s+$/, "");
          return { hasFence: true, unclosed: false, body };
        }
        continue;
      }
      if (openFence.char === "`") {
        if (sawHeading) sawFenceAfterHeading = true;
        bodyLines.push(line);
      }
      continue;
    }

    if (!openFence) {
      if (/^#{1,6}\s/.test(line)) break;
      continue;
    }

    if (openFence.char === "`") {
      if (WHATS_NEW_HEADING_LINE_RE.test(line)) {
        return { hasFence: true, unclosed: true, body: null };
      }
      if (/^#{1,6}\s/.test(line)) sawHeading = true;
      bodyLines.push(line);
    }
  }

  if (openFence && openFence.char === "`") {
    return { hasFence: true, unclosed: true, body: null };
  }
  return { hasFence: false, unclosed: false, body: null };
}

export function parseWhatsNew(markdown, { marketingVersion = null } = {}) {
  const source = String(markdown ?? "");
  if (!source.trim()) {
    return { text: null, reason: "metadata file is empty", headingVersion: null, matched: false };
  }
  const sections = [];
  const headingRe = new RegExp(WHATS_NEW_HEADING_SOURCE, "gim");
  for (const match of source.matchAll(headingRe)) {
    const heading = match[0];
    const versionMatch = heading.match(/\b(\d+\.\d+(?:\.\d+)?)\b/);
    const headingVersion = versionMatch ? versionMatch[1] : null;
    const start = (match.index ?? 0) + heading.length;
    const parsed = parseWhatsNewSection(source.slice(start));
    sections.push({ headingVersion, ...parsed });
  }
  if (sections.length === 0) {
    return {
      text: null,
      reason: "APP_STORE_METADATA.md has no What's New heading",
      headingVersion: null,
      matched: false,
    };
  }

  let section = sections[0];
  if (marketingVersion) {
    const matched = sections.find((item) => item.headingVersion === marketingVersion);
    if (!matched) {
      const found = sections.map((item) => item.headingVersion || "unversioned").join(", ");
      return {
        text: null,
        reason: `APP_STORE_METADATA.md What's New does not include ${marketingVersion} (found ${found})`,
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
    const parsed = parseWhatsNew(metadataMarkdown, { marketingVersion });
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
  locale = "en-US",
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
