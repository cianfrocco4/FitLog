/**
 * Idempotent App Store Connect localization writes.
 * request(path, options) matches scripts/asc/client.mjs ascRequest without a token.
 */

import {
  APP_INFO_FIELDS,
  VERSION_LOCALIZATION_FIELDS,
  findLocalization,
  isDuplicateLocaleConflict,
  localizationAttributes,
  planMetadataSync,
} from "./logic.mjs";

export const LOCALIZATION_PAGE_LIMIT = 200;
export const LOCALIZATION_MAX_PAGES = 5;

export function appInfoLocalizationsPath(appInfoId) {
  return `/v1/appInfos/${encodeURIComponent(appInfoId)}/appInfoLocalizations?limit=${LOCALIZATION_PAGE_LIMIT}`;
}

export function versionLocalizationsPath(versionId) {
  return `/v1/appStoreVersions/${encodeURIComponent(versionId)}/appStoreVersionLocalizations?limit=${LOCALIZATION_PAGE_LIMIT}`;
}

/** Follow links.next so a locale past the first page is still found. */
export async function fetchAllLocalizationPages(request, firstPath, { maxPages = LOCALIZATION_MAX_PAGES } = {}) {
  const items = [];
  let next = firstPath;
  let pages = 0;
  while (next && pages < maxPages) {
    const body = await request(next);
    pages += 1;
    if (Array.isArray(body?.data)) items.push(...body.data);
    next = body?.links?.next || null;
  }
  if (next) {
    throw new Error(
      `App Store Connect localization list was truncated after ${maxPages} pages (${firstPath}). Refusing to sync with a partial locale list.`
    );
  }
  return items;
}

export async function fetchAppInfoLocalizations(request, appInfoId) {
  return fetchAllLocalizationPages(request, appInfoLocalizationsPath(appInfoId));
}

export async function fetchVersionLocalizations(request, versionId) {
  return fetchAllLocalizationPages(request, versionLocalizationsPath(versionId));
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

function planAgainstCurrent({
  desired,
  locale,
  includeWhatsNew,
  appInfoLocalization,
  versionLocalization,
}) {
  return planMetadataSync({
    desired,
    currentAppInfo: appInfoLocalization
      ? localizationAttributes(appInfoLocalization, APP_INFO_FIELDS)
      : null,
    currentVersion: versionLocalization
      ? localizationAttributes(versionLocalization, VERSION_LOCALIZATION_FIELDS)
      : null,
    locale,
    includeWhatsNew,
  });
}

async function recoverDuplicateLocalization({
  fetchList,
  locale,
  kind,
  originalError,
}) {
  const found = findLocalization(await fetchList(), locale);
  if (!found?.id) {
    throw new Error(
      `App Store Connect reported a duplicate ${locale} ${kind}, but a re-fetch did not return that locale. Original error: ${originalError?.message || originalError}`
    );
  }
  return found;
}

async function patchLocalization(request, {
  type,
  id,
  changes,
  locale,
  label,
  log,
}) {
  if (!changes.length) {
    return { action: "unchanged", id };
  }
  await request(`/v1/${type}/${encodeURIComponent(id)}`, {
    method: "PATCH",
    body: {
      data: {
        type,
        id,
        attributes: attributesForPatch(changes),
      },
    },
  });
  log(`updated ${locale} ${label} (${id})`);
  return { action: "updated", id };
}

async function applyAppInfoLocalization(request, {
  appInfoId,
  locale,
  desired,
  includeWhatsNew,
  appInfoLocalization,
  log,
}) {
  let current = appInfoLocalization;
  if (appInfoId) {
    current = findLocalization(await fetchAppInfoLocalizations(request, appInfoId), locale) || current;
  }

  const planned = planAgainstCurrent({
    desired,
    locale,
    includeWhatsNew,
    appInfoLocalization: current,
    versionLocalization: null,
  });
  if (!planned.ok) throw new Error(planned.errors.join(" "));

  if (current) {
    return {
      localization: current,
      result: await patchLocalization(request, {
        type: "appInfoLocalizations",
        id: current.id,
        changes: planned.plan.appInfo.changes,
        locale,
        label: "appInfoLocalization",
        log,
      }),
    };
  }

  try {
    const created = await request("/v1/appInfoLocalizations", {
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
    log(`created ${locale} appInfoLocalization (${id})`);
    return {
      localization: created.data,
      result: { action: "created", id },
    };
  } catch (err) {
    if (!isDuplicateLocaleConflict(err)) throw err;
    const recovered = await recoverDuplicateLocalization({
      fetchList: () => fetchAppInfoLocalizations(request, appInfoId),
      locale,
      kind: "appInfoLocalization",
      originalError: err,
    });
    log(`found existing ${locale} appInfoLocalization after duplicate (${recovered.id}); updating`);
    const replanned = planAgainstCurrent({
      desired,
      locale,
      includeWhatsNew,
      appInfoLocalization: recovered,
      versionLocalization: null,
    });
    if (!replanned.ok) throw new Error(replanned.errors.join(" "));
    return {
      localization: recovered,
      result: await patchLocalization(request, {
        type: "appInfoLocalizations",
        id: recovered.id,
        changes: replanned.plan.appInfo.changes,
        locale,
        label: "appInfoLocalization",
        log,
      }),
    };
  }
}

async function applyVersionLocalization(request, {
  versionId,
  locale,
  desired,
  includeWhatsNew,
  versionLocalization,
  log,
}) {
  let current = versionLocalization;
  if (versionId) {
    current = findLocalization(await fetchVersionLocalizations(request, versionId), locale) || current;
  }

  const planned = planAgainstCurrent({
    desired,
    locale,
    includeWhatsNew,
    appInfoLocalization: null,
    versionLocalization: current,
  });
  if (!planned.ok) throw new Error(planned.errors.join(" "));

  if (current) {
    return patchLocalization(request, {
      type: "appStoreVersionLocalizations",
      id: current.id,
      changes: planned.plan.versionLocalization.changes,
      locale,
      label: "appStoreVersionLocalization",
      log,
    });
  }

  try {
    const created = await request("/v1/appStoreVersionLocalizations", {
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
    log(`created ${locale} appStoreVersionLocalization (${id})`);
    return { action: "created", id };
  } catch (err) {
    if (!isDuplicateLocaleConflict(err)) throw err;
    const recovered = await recoverDuplicateLocalization({
      fetchList: () => fetchVersionLocalizations(request, versionId),
      locale,
      kind: "appStoreVersionLocalization",
      originalError: err,
    });
    log(`found existing ${locale} appStoreVersionLocalization after duplicate (${recovered.id}); updating`);
    const replanned = planAgainstCurrent({
      desired,
      locale,
      includeWhatsNew,
      appInfoLocalization: null,
      versionLocalization: recovered,
    });
    if (!replanned.ok) throw new Error(replanned.errors.join(" "));
    return patchLocalization(request, {
      type: "appStoreVersionLocalizations",
      id: recovered.id,
      changes: replanned.plan.versionLocalization.changes,
      locale,
      label: "appStoreVersionLocalization",
      log,
    });
  }
}

/**
 * Create or update one locale. Re-fetches before writes so an App Store Connect
 * auto-created appStoreVersionLocalization is patched instead of posted.
 */
export async function applyMetadataSync(request, {
  appInfoId,
  versionId,
  locale,
  desired,
  includeWhatsNew = true,
  appInfoLocalization = null,
  versionLocalization = null,
  log = console.log,
} = {}) {
  const appInfo = await applyAppInfoLocalization(request, {
    appInfoId,
    locale,
    desired,
    includeWhatsNew,
    appInfoLocalization,
    log,
  });

  let currentVersionLocalization = versionLocalization;
  if (versionId && appInfo.result.action === "created") {
    // Creating an appInfoLocalization makes ASC insert the matching version localization.
    currentVersionLocalization = findLocalization(
      await fetchVersionLocalizations(request, versionId),
      locale
    ) || currentVersionLocalization;
  }

  const versionResult = versionId
    ? await applyVersionLocalization(request, {
      versionId,
      locale,
      desired,
      includeWhatsNew,
      versionLocalization: currentVersionLocalization,
      log,
    })
    : null;

  return {
    appInfo: appInfo.result,
    versionLocalization: versionResult,
  };
}

export async function upsertWhatsNew(request, versionId, locale, text, { log = console.log } = {}) {
  const applyExisting = async (existing) => {
    if ((existing.attributes?.whatsNew || "") === text) {
      return { action: "unchanged", id: existing.id };
    }
    await request(`/v1/appStoreVersionLocalizations/${encodeURIComponent(existing.id)}`, {
      method: "PATCH",
      body: {
        data: {
          type: "appStoreVersionLocalizations",
          id: existing.id,
          attributes: { whatsNew: text },
        },
      },
    });
    log(`updated ${locale} whatsNew (${existing.id})`);
    return { action: "updated", id: existing.id };
  };

  const existing = findLocalization(await fetchVersionLocalizations(request, versionId), locale);
  if (existing) return applyExisting(existing);

  try {
    const created = await request("/v1/appStoreVersionLocalizations", {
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
  } catch (err) {
    if (!isDuplicateLocaleConflict(err)) throw err;
    const recovered = await recoverDuplicateLocalization({
      fetchList: () => fetchVersionLocalizations(request, versionId),
      locale,
      kind: "appStoreVersionLocalization",
      originalError: err,
    });
    return applyExisting(recovered);
  }
}
