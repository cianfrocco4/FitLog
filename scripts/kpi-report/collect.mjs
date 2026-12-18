/**
 * Collects App Store Connect and RevenueCat KPIs.
 * Live mode requires the existing APP_STORE_CONNECT_* secrets.
 * Missing RevenueCat secrets do not fail the run.
 */

import { ascGetAll } from "../asc/client.mjs";
import { makeAscToken } from "../asc/jwt.mjs";
import {
  ASC_SECRETS,
  FINANCE_KEYS,
  OPTIONAL_VENDOR_SECRET,
} from "./catalog.mjs";
import {
  assembleFinance,
  missingSecretNotice,
  misconfiguredKeyNotice,
  revenueCatFields,
  revenueCatIssue,
  roundMoney,
} from "./finance.mjs";
import { ascGetText, ascSend, downloadSignedReport, rcGet } from "./http.mjs";
import {
  chooseAnalyticsReports,
  combineAnalyticsInstances,
  findProductSegmentId,
  mergeSalesSummaries,
  parseChartBody,
  parseOverviewMetrics,
  summarizeAnalyticsCsv,
  summarizeSalesTsv,
} from "./parse.mjs";

const LIVE_STATES = new Set(["READY_FOR_SALE", "READY_FOR_DISTRIBUTION"]);

const CHART_SPECS = [
  { name: "mrr", signal: "mrr", mode: "snapshot", segment: false },
  { name: "arr", signal: "arr", mode: "snapshot", segment: false },
  { name: "trials_new", signal: "trialsNew", mode: "flow", segment: false },
  { name: "trials", signal: "trials", mode: "snapshot", segment: false },
  { name: "actives", signal: "actives", mode: "snapshot", segment: true },
  { name: "actives_new", signal: "activesNew", mode: "flow", segment: true },
  { name: "trial_conversion", signal: "trialConversion", mode: "flow", segment: false },
  { name: "trial_conversion_rate", signal: "trialConversionRate", mode: "snapshot", segment: false },
  { name: "churn", signal: "churn", mode: "snapshot", segment: false },
  { name: "mrr_movement", signal: "mrrMovement", mode: "flow", segment: false },
  { name: "refunds", signal: "refunds", mode: "flow", segment: false },
  { name: "subscription_retention", signal: "retention", mode: "retention", segment: true },
  { name: "non-subscription_purchases", signal: "nonSubscription", mode: "flow", segment: true },
  { name: "ltv_per_paying_customer", signal: "ltv", mode: "snapshot", segment: false },
];

const CHART_FIELDS = {
  mrr: ["gross_mrr", "net_mrr", "arr", "revenue_churn_rate"],
  arr: ["arr"],
  trialsNew: ["trials_started", "trial_to_paid_rate", "download_to_trial_rate"],
  trials: ["active_trials"],
  actives: ["active_paid_subscriptions", "active_subscribers_by_plan", "logo_churn_rate", "arppu"],
  activesNew: ["new_paid_by_plan"],
  trialConversion: ["trial_to_paid_conversions", "trial_to_paid_rate"],
  trialConversionRate: ["trial_to_paid_rate"],
  churn: ["churned_subscriptions", "logo_churn_rate", "estimated_ltv"],
  retention: ["renewal_rate_by_plan", "m2_paid_retention", "m3_paid_retention", "m12_annual_renewal_rate"],
  mrrMovement: ["revenue_churn_rate"],
  refunds: ["refund_count", "refund_amount"],
  nonSubscription: ["lifetime_units_sold", "new_paid_by_plan", "active_subscribers_by_plan"],
  ltv: ["estimated_ltv"],
};

export function parseLookbackDays(value) {
  if (value == null || String(value).trim() === "") return 7;
  const parsed = Number(value);
  if (!Number.isInteger(parsed) || parsed < 1 || parsed > 31) {
    throw new Error(
      `lookback days must be an integer from 1 to 31 (got ${JSON.stringify(String(value))}).`
    );
  }
  return parsed;
}

export function isoDate(date) {
  return date.toISOString().slice(0, 10);
}

export function addUtcDays(date, days) {
  const next = new Date(date.getTime());
  next.setUTCDate(next.getUTCDate() + days);
  return next;
}

const SALES_READY_HOUR_PT = 8;
const ANALYTICS_COMPLETE_LAG_DAYS = 2;

/** Calendar date and hour in America/Los_Angeles. Daily App Store reports use that clock. */
export function pacificClock(date) {
  const parts = new Intl.DateTimeFormat("en-US", {
    timeZone: "America/Los_Angeles",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    hourCycle: "h23",
  }).formatToParts(date);
  const value = (type) => parts.find((part) => part.type === type)?.value;
  const hour = Number(value("hour"));
  return {
    date: `${value("year")}-${value("month")}-${value("day")}`,
    hour: hour === 24 ? 0 : hour,
  };
}

function shiftIsoDate(iso, days) {
  return isoDate(addUtcDays(new Date(`${iso}T00:00:00.000Z`), days));
}

/**
 * Last event date that both sales and analytics have finished.
 * Sales for a Pacific date are published the next day by 8 a.m. PT.
 * Analytics for a date are still partial until two days later.
 */
export function settledWindowEnd(asOf) {
  const clock = pacificClock(asOf);
  const salesLag = clock.hour >= SALES_READY_HOUR_PT ? 1 : 2;
  const salesEnd = shiftIsoDate(clock.date, -salesLag);
  const analyticsEnd = shiftIsoDate(clock.date, -ANALYTICS_COMPLETE_LAG_DAYS);
  return salesEnd < analyticsEnd ? salesEnd : analyticsEnd;
}

/** Last `lookbackDays` settled dates, inclusive. Yesterday is excluded while Apple is still revising it. */
export function windowFor(asOf, lookbackDays) {
  const end = settledWindowEnd(asOf);
  const start = shiftIsoDate(end, -(lookbackDays - 1));
  return { start, end };
}

/**
 * Discovery and Engagement is final one day later than downloads.
 * Use a window of the same length that ends a day earlier, so its last date
 * can actually be finalized on the run day.
 */
export function engagementWindow(window) {
  return {
    start: shiftIsoDate(window.start, -1),
    end: shiftIsoDate(window.end, -1),
  };
}

export function datesInWindow(window) {
  const dates = [];
  let cursor = new Date(`${window.start}T00:00:00.000Z`);
  const end = new Date(`${window.end}T00:00:00.000Z`);
  while (cursor.getTime() <= end.getTime()) {
    dates.push(isoDate(cursor));
    cursor = addUtcDays(cursor, 1);
  }
  return dates;
}

export function readAscCredentials(env) {
  const missing = ASC_SECRETS.filter((name) => !String(env[name] ?? "").trim());
  if (missing.length) {
    throw new Error(
      `Missing required env var(s): ${missing.join(", ")}. ` +
        "Use the same App Store Connect GitHub Actions secrets as ASC Review Intake and ASC Release."
    );
  }
  return {
    issuerId: env.APP_STORE_CONNECT_ISSUER_ID.trim(),
    keyId: env.APP_STORE_CONNECT_KEY_ID.trim(),
    privateKey: env.APP_STORE_CONNECT_PRIVATE_KEY.trim(),
    appId: env.APP_STORE_CONNECT_APP_ID.trim(),
    vendorNumber: String(env[OPTIONAL_VENDOR_SECRET] ?? "").trim(),
  };
}

export function readRevenueCatConfig(env) {
  const key = String(env.REVENUECAT_API_KEY ?? "").trim();
  const projectId = String(env.REVENUECAT_PROJECT_ID ?? "").trim();
  const missing = [];
  if (!key) missing.push("REVENUECAT_API_KEY");
  if (!projectId) missing.push("REVENUECAT_PROJECT_ID");
  return {
    key,
    projectId,
    missing,
    misconfigured: Boolean(key) && key.startsWith("appl_"),
  };
}

function emptyRevenueCatSignals() {
  return {
    overview: { byId: {}, list: [] },
    charts: {},
    revenue: { gross: null, proceeds: null },
    lifetimeCumulative: null,
  };
}

function emptyStoreSignals() {
  return {
    firstTimeDownloads: null,
    salesRead: false,
    salesProceeds: null,
    salesRefundUnits: null,
    salesRefundProceeds: null,
    sawLifetimeSku: false,
    lifetimeUnits: null,
  };
}

function permissionKind(err) {
  return err?.status === 401 || err?.status === 403 ? "permission" : "unavailable";
}

function average(numbers) {
  if (!numbers.length) return null;
  return numbers.reduce((sum, value) => sum + value, 0) / numbers.length;
}

function mapReview(item) {
  const attributes = item.attributes || {};
  return {
    id: item.id,
    rating: typeof attributes.rating === "number" ? attributes.rating : null,
    title: attributes.title || "",
    body: attributes.body || "",
    reviewer: attributes.reviewerNickname || "",
    territory: attributes.territory || "",
    createdDate: attributes.createdDate || "",
  };
}

function mapVersion(item) {
  const attributes = item.attributes || {};
  return {
    id: item.id,
    version: attributes.versionString || null,
    state: attributes.appStoreState || null,
    platform: attributes.platform || null,
    created_date: attributes.createdDate || null,
  };
}

function planFields(signal) {
  if (signal === "actives") return ["active_subscribers_by_plan"];
  if (signal === "activesNew") return ["new_paid_by_plan"];
  if (signal === "nonSubscription") return ["lifetime_units_sold"];
  if (signal === "retention") return ["renewal_rate_by_plan", "m12_annual_renewal_rate"];
  return [];
}

function vendorIssue() {
  return {
    id: OPTIONAL_VENDOR_SECRET,
    kind: "secret",
    detail:
      "Optional GitHub Actions secret APP_STORE_CONNECT_VENDOR_NUMBER is not set. " +
      "Find it in App Store Connect → Payments and Financial Reports. " +
      "GET /v1/salesReports needs it. Sales proceeds, sales-report refunds, and lifetime SKU units stay null unless RevenueCat returned them.",
    fields: ["period_net_proceeds", "refund_count", "refund_amount", "lifetime_units_sold"],
  };
}

function buildReport({ mode, asOf, lookbackDays, window, assembled, appStoreConnect, revenuecat }) {
  return {
    schema_version: 1,
    generated_at: asOf,
    mode,
    as_of_utc: asOf,
    lookback_days: lookbackDays,
    window,
    missing_sources: assembled.missing_sources,
    finance: assembled.finance,
    field_sources: assembled.field_sources,
    field_notes: assembled.field_notes,
    app_store_connect: appStoreConnect,
    revenuecat,
  };
}

function dryRunReport({ env, asOf, lookbackDays, window }) {
  const rcConfig = readRevenueCatConfig(env);
  const missingAsc = ASC_SECRETS.filter((name) => !String(env[name] ?? "").trim());
  const issues = [
    {
      id: "dry_run",
      kind: "unavailable",
      detail:
        "Dry run did not call App Store Connect or RevenueCat. Re-run without --dry-run (workflow input dry_run unchecked) to collect live KPIs. Every metric stays null so a dry run cannot be read as zero.",
      fields: FINANCE_KEYS.filter(
        (key) =>
          !["paid_acquisition_spend", "as_of_utc", "lookback_days", "missing_sources"].includes(key)
      ),
    },
    ...revenueCatIssue(rcConfig),
  ];
  if (missingAsc.length) {
    issues.push({
      id: "app_store_connect",
      kind: "secret",
      detail:
        `Missing App Store Connect secret(s): ${missingAsc.join(", ")}. ` +
        "Live runs fail until these are set. They are the same secrets as ASC Review Intake and ASC Release.",
      fields: ["first_time_downloads", "download_to_trial_rate"],
    });
  }
  if (!String(env[OPTIONAL_VENDOR_SECRET] ?? "").trim()) issues.push(vendorIssue());

  let notice = "Dry run: no live API calls were made.";
  let status = "dry-run";
  if (rcConfig.misconfigured) {
    status = "misconfigured";
    notice = `${notice} ${misconfiguredKeyNotice()}`;
  } else if (rcConfig.missing.length) {
    status = "missing_secrets";
    notice = `${notice} ${missingSecretNotice(rcConfig.missing)}`;
  }

  const assembled = assembleFinance(
    {
      revenueCat: emptyRevenueCatSignals(),
      appStore: emptyStoreSignals(),
      issues,
    },
    { asOf, lookbackDays }
  );
  return buildReport({
    mode: "dry-run",
    asOf,
    lookbackDays,
    window,
    assembled,
    appStoreConnect: {
      status: "dry-run",
      app: null,
      versions: [],
      live_version: null,
      ratings: null,
      reviews: [],
      apple_review_summaries: [],
      sales: { status: "dry-run", days: null, app_units: null, update_units: null, proceeds: null },
      analytics: {
        status: "dry-run",
        impressions: null,
        product_page_views: null,
        first_time_downloads: null,
        crashes: null,
        sessions: null,
        crashes_per_1000_sessions: null,
        request_created: false,
      },
      errors: [],
    },
    revenuecat: {
      status,
      missing_secrets: rcConfig.missing,
      project_id_configured: Boolean(rcConfig.projectId),
      notice,
      overview: [],
      chart_errors: {},
    },
  });
}

export async function collectReport({
  env = process.env,
  now = new Date(),
  dryRun = false,
  lookbackDays,
} = {}) {
  const days = parseLookbackDays(lookbackDays ?? env.KPI_LOOKBACK_DAYS);
  const asOf = now.toISOString();
  const window = windowFor(now, days);
  if (dryRun) return dryRunReport({ env, asOf, lookbackDays: days, window });

  const creds = readAscCredentials(env);
  const token = makeAscToken({
    issuerId: creds.issuerId,
    keyId: creds.keyId,
    privateKeyPem: creds.privateKey,
  });
  const issues = [];
  const asc = await collectAppStore({ token, creds, window, lookbackDays: days, now, issues });
  const revenuecat = await collectRevenueCat({ env, window, issues });
  const assembled = assembleFinance(
    {
      revenueCat: revenuecat.signals,
      appStore: asc.signals,
      issues,
    },
    { asOf, lookbackDays: days }
  );
  return buildReport({
    mode: "live",
    asOf,
    lookbackDays: days,
    window,
    assembled,
    appStoreConnect: asc.section,
    revenuecat: revenuecat.section,
  });
}

async function collectAppStore({ token, creds, window, lookbackDays, now, issues }) {
  const errors = [];
  const appBody = await ascSend(
    token,
    `/v1/apps/${encodeURIComponent(creds.appId)}?fields[apps]=name,bundleId`
  );
  const appAttributes = appBody?.data?.attributes || {};
  const app = {
    id: creds.appId,
    name: appAttributes.name || null,
    bundle_id: appAttributes.bundleId || null,
  };

  let versions = [];
  try {
    const versionBody = await ascSend(
      token,
      `/v1/apps/${encodeURIComponent(creds.appId)}/appStoreVersions?limit=10&fields[appStoreVersions]=versionString,appStoreState,createdDate,platform`
    );
    versions = (versionBody?.data || []).map(mapVersion);
  } catch (err) {
    errors.push({ id: "app_store_versions", status: err.status ?? null, message: err.message });
  }

  let reviews = [];
  let reviewsOk = false;
  try {
    const query = new URLSearchParams({
      limit: "50",
      sort: "-createdDate",
      "fields[customerReviews]": "rating,title,body,reviewerNickname,createdDate,territory",
    });
    const reviewBody = await ascSend(
      token,
      `/v1/apps/${encodeURIComponent(creds.appId)}/customerReviews?${query}`
    );
    reviews = (reviewBody?.data || []).map(mapReview);
    reviewsOk = true;
  } catch (err) {
    errors.push({ id: "customer_reviews", status: err.status ?? null, message: err.message });
  }

  const summaries = [];
  try {
    const summaryBody = await ascSend(
      token,
      `/v1/apps/${encodeURIComponent(creds.appId)}/customerReviewSummarizations?filter[platform]=IOS&limit=10&fields[customerReviewSummarizations]=createdDate,locale,platform,text,territory`
    );
    for (const item of summaryBody?.data || []) {
      const attributes = item.attributes || {};
      if (!attributes.text) continue;
      summaries.push({
        territory: attributes.territory || null,
        locale: attributes.locale || null,
        text: attributes.text,
        created_date: attributes.createdDate || null,
      });
    }
  } catch (err) {
    errors.push({ id: "customer_review_summarizations", status: err.status ?? null, message: err.message });
  }

  const ratings = await lookupRatings(creds.appId, reviews, reviewsOk, errors);
  const sales = await collectSales({ token, creds, window, issues, errors });
  const analytics = await collectAnalytics(token, creds.appId, window, issues, errors);

  const signals = {
    firstTimeDownloads: analytics.first_time_downloads,
    salesRead: sales.read,
    salesProceeds: sales.read ? sales.proceeds : null,
    salesRefundUnits: sales.read ? sales.refund_units : null,
    salesRefundProceeds: sales.read ? sales.refund_proceeds : null,
    sawLifetimeSku: sales.saw_lifetime_sku,
    lifetimeUnits: sales.lifetime_units,
  };

  const partial =
    errors.length > 0 ||
    analytics.status === "partial" ||
    analytics.status === "requested" ||
    sales.status === "partial" ||
    sales.status === "skipped";
  return {
    signals,
    section: {
      status: partial ? "partial" : "ok",
      app,
      versions,
      live_version: versions.find((version) => LIVE_STATES.has(version.state)) || null,
      ratings,
      reviews: reviews.slice(0, 20),
      apple_review_summaries: summaries,
      sales: {
        status: sales.status,
        days: sales.read ? sales.days : null,
        app_units: sales.read ? sales.app_units : null,
        update_units: sales.read ? sales.update_units : null,
        proceeds: sales.read ? sales.proceeds : null,
        refund_units: sales.read ? sales.refund_units : null,
        refund_proceeds: sales.read ? sales.refund_proceeds : null,
      },
      analytics,
      errors,
    },
  };
}

async function lookupRatings(appId, reviews, reviewsOk, errors) {
  const recentCount = reviewsOk ? reviews.length : null;
  const recentAverage = reviewsOk
    ? average(reviews.map((review) => review.rating).filter((rating) => rating != null))
    : null;
  const ratings = {
    storefront_average: null,
    storefront_count: null,
    current_version_average: null,
    current_version_count: null,
    recent_review_count: recentCount,
    recent_review_average: recentAverage,
    source: null,
  };
  try {
    const res = await fetch(
      `https://itunes.apple.com/lookup?id=${encodeURIComponent(appId)}&country=us`,
      { signal: AbortSignal.timeout(20000) }
    );
    if (!res.ok) throw new Error(`iTunes lookup HTTP ${res.status}`);
    const body = await res.json();
    const result = body?.results?.[0];
    if (!result) return ratings;
    ratings.storefront_average = typeof result.averageUserRating === "number" ? result.averageUserRating : null;
    ratings.storefront_count = typeof result.userRatingCount === "number" ? result.userRatingCount : null;
    ratings.current_version_average =
      typeof result.averageUserRatingForCurrentVersion === "number"
        ? result.averageUserRatingForCurrentVersion
        : null;
    ratings.current_version_count =
      typeof result.userRatingCountForCurrentVersion === "number"
        ? result.userRatingCountForCurrentVersion
        : null;
    ratings.source = "itunes_lookup";
  } catch (err) {
    errors.push({ id: "itunes_lookup", status: null, message: err.message });
  }
  return ratings;
}

const EMPTY_SALES_TSV = "SKU\tProduct Type Identifier\tUnits\tDeveloper Proceeds\tCurrency of Proceeds\n";

/** Apple uses 404 both for "not published yet" and for a day that had no sales. */
export function isNoSalesReport(err) {
  if (err?.status !== 404) return false;
  const details = [
    err.message,
    ...(Array.isArray(err.body?.errors) ? err.body.errors.map((error) => error.detail || error.title || "") : []),
  ].join(" ");
  return /no sales/i.test(details);
}

function emptySales(status) {
  return {
    status,
    read: false,
    days: null,
    app_units: null,
    update_units: null,
    proceeds: null,
    refund_units: null,
    refund_proceeds: null,
    saw_lifetime_sku: false,
    lifetime_units: null,
  };
}

async function collectSales({ token, creds, window, issues, errors }) {
  if (!creds.vendorNumber) {
    issues.push(vendorIssue());
    return emptySales("skipped");
  }

  const dates = datesInWindow(window);
  const parts = [];
  const missingDates = [];
  let denied = false;
  for (const date of dates) {
    const params = new URLSearchParams({
      "filter[frequency]": "DAILY",
      "filter[reportType]": "SALES",
      "filter[reportSubType]": "SUMMARY",
      "filter[vendorNumber]": creds.vendorNumber,
      "filter[reportDate]": date,
      "filter[version]": "1_0",
    });
    try {
      const text = await ascGetText(token, `/v1/salesReports?${params}`);
      parts.push(summarizeSalesTsv(text));
    } catch (err) {
      if (isNoSalesReport(err)) {
        parts.push(summarizeSalesTsv(EMPTY_SALES_TSV));
        continue;
      }
      missingDates.push(date);
      if (err.status === 404) continue;
      errors.push({ id: "sales_reports", status: err.status ?? null, message: err.message });
      if (err.status === 401 || err.status === 403) {
        denied = true;
        issues.push({
          id: "app_store_connect_sales",
          kind: "permission",
          detail: `${err.message} Sales and Trends requires a key with access to sales reports (Admin, Finance, or Sales).`,
          fields: ["period_net_proceeds", "refund_count", "refund_amount", "lifetime_units_sold"],
        });
        break;
      }
    }
  }

  const complete = missingDates.length === 0 && parts.length === dates.length;
  const merged = mergeSalesSummaries(parts);
  if (!complete || !merged) {
    if (!denied) {
      issues.push({
        id: "app_store_connect_sales",
        kind: "unavailable",
        detail:
          `Daily SALES summaries are missing for ${missingDates.join(", ") || "the lookback window"}. ` +
          "A missing day is not treated as zero, and a partial download is not used as the period total.",
        fields: ["period_net_proceeds", "refund_count", "refund_amount", "lifetime_units_sold"],
      });
    }
    return emptySales("partial");
  }

  const moneyReady = merged.moneyReady && merged.proceeds != null;
  if (!moneyReady) {
    issues.push({
      id: "app_store_connect_sales_currency",
      kind: "unavailable",
      detail:
        "ASC sales Developer Proceeds is only summed when every money row has Currency of Proceeds USD. Mixed or unlabeled currencies stay null instead of being added together.",
      fields: ["period_net_proceeds", "refund_amount"],
    });
  }

  return {
    status: moneyReady ? "ok" : "partial",
    read: true,
    days: merged.days,
    app_units: merged.appUnits,
    update_units: merged.updateUnits,
    proceeds: moneyReady ? roundMoney(merged.proceeds) : null,
    refund_units: merged.refundUnits,
    refund_proceeds: moneyReady ? roundMoney(merged.refundProceeds) : null,
    saw_lifetime_sku: merged.sawLifetimeSku,
    lifetime_units: merged.lifetimeUnits,
  };
}

async function collectAnalytics(token, appId, window, issues, errors) {
  const analytics = {
    status: "skipped",
    impressions: null,
    product_page_views: null,
    first_time_downloads: null,
    crashes: null,
    sessions: null,
    unique_devices: null,
    crashes_per_1000_sessions: null,
    request_created: false,
    reports_seen: [],
  };
  const fields = ["first_time_downloads", "download_to_trial_rate"];

  let requestId = null;
  try {
    const listed = await ascSend(
      token,
      `/v1/apps/${encodeURIComponent(appId)}/analyticsReportRequests?filter[accessType]=ONGOING&limit=10`
    );
    const requests = listed?.data || [];
    const active = requests.find((item) => item.attributes?.stoppedDueToInactivity !== true);
    requestId = active?.id || null;
    if (!requestId) {
      const created = await ascSend(token, "/v1/analyticsReportRequests", {
        method: "POST",
        body: {
          data: {
            type: "analyticsReportRequests",
            attributes: { accessType: "ONGOING" },
            relationships: { app: { data: { type: "apps", id: appId } } },
          },
        },
      });
      analytics.request_created = true;
      analytics.status = "requested";
      requestId = created?.data?.id || null;
      issues.push({
        id: "app_store_connect_analytics",
        kind: "unavailable",
        detail:
          "No active ONGOING analytics report request existed, so this run created one. Apple usually needs a day or two before instances exist. Impressions, product page views, and first-time downloads are null for this run.",
        fields,
      });
      return analytics;
    }
  } catch (err) {
    analytics.status = "partial";
    errors.push({ id: "analytics_report_requests", status: err.status ?? null, message: err.message });
    issues.push({
      id: "app_store_connect_analytics",
      kind: permissionKind(err),
      detail:
        `${err.message} Analytics Reports need an API key with Admin or Sales and Reports access. ` +
        "An App Manager key can still read versions and reviews. first_time_downloads stays null.",
      fields,
    });
    return analytics;
  }

  try {
    const { data } = await ascGetAll(
      token,
      `/v1/analyticsReportRequests/${requestId}/reports?limit=200`,
      { maxPages: 3 }
    );
    for (const report of data) analytics.reports_seen.push(report.attributes?.name || report.id);
    const picked = chooseAnalyticsReports(data);
    analytics.report_variants = Object.fromEntries(
      Object.entries(picked).map(([kind, report]) => [kind, report.variant])
    );

    const loaded = {};
    for (const [kind, report] of Object.entries(picked)) {
      const finalizedLagDays = kind === "engagement" ? 3 : 2;
      const reportWindow = kind === "engagement" ? engagementWindow(window) : window;
      loaded[kind] = await loadAnalyticsReport(token, report, reportWindow, errors, finalizedLagDays);
    }

    const engagement = loaded.engagement;
    const downloadsReport = loaded.downloads;
    const crashesReport = loaded.crashes;
    const sessionsReport = loaded.sessions;
    const engagementMetrics = publishAnalytics(engagement);
    const downloadMetrics = publishAnalytics(downloadsReport);
    const crashMetrics = publishAnalytics(crashesReport);
    const sessionMetrics = publishAnalytics(sessionsReport);
    analytics.engagement_window = engagementWindow(window);
    analytics.impressions = engagementMetrics.impressions;
    analytics.product_page_views = engagementMetrics.productPageViews;
    analytics.first_time_downloads = downloadMetrics.firstTimeDownloads;
    analytics.crashes = crashMetrics.crashes;
    analytics.sessions = sessionMetrics.sessions;
    analytics.unique_devices = crashMetrics.uniqueDevices;
    if (analytics.crashes != null && analytics.sessions != null && analytics.sessions > 0) {
      analytics.crashes_per_1000_sessions = (analytics.crashes / analytics.sessions) * 1000;
    }
    if ([engagement, downloadsReport, crashesReport, sessionsReport].some((item) => item && !item.complete)) {
      analytics.status = "partial";
      issues.push({
        id: "app_store_connect_analytics_incomplete",
        kind: "unavailable",
        detail:
          "An analytics instance was undated, failed to download, was truncated, or still has a lookback date inside Apple's completion lag (2 days for downloads, 3 days for Discovery and Engagement). That report stays null instead of publishing a shorter sum as the full window.",
        fields,
      });
    }

    if (!picked.downloads) {
      issues.push({
        id: "asc_analytics_downloads_report",
        kind: "unavailable",
        detail:
          'The ONGOING analytics request has no report whose name contains "download", so first-time downloads stay null.',
        fields,
      });
    } else if (analytics.first_time_downloads == null) {
      issues.push({
        id: "asc_analytics_downloads_instances",
        kind: "unavailable",
        detail: `No App Store Downloads rows with a Download Type column were ready for ${window.start}–${window.end}. first_time_downloads stays null.`,
        fields,
      });
    }
    if (analytics.status !== "partial") analytics.status = "ok";
    return analytics;
  } catch (err) {
    analytics.status = "partial";
    errors.push({ id: "analytics_reports", status: err.status ?? null, message: err.message });
    issues.push({
      id: "app_store_connect_analytics",
      kind: permissionKind(err),
      detail: err.message,
      fields,
    });
    return analytics;
  }
}

function publishAnalytics(loaded) {
  if (!loaded?.complete) {
    return {
      impressions: null,
      productPageViews: null,
      firstTimeDownloads: null,
      crashes: null,
      sessions: null,
      uniqueDevices: null,
    };
  }
  return loaded.metrics;
}

async function loadAnalyticsReport(token, report, window, errors, finalizedLagDays) {
  const listed = await listInstances(token, report.id, window);
  if (listed.truncated) {
    return { complete: false, metrics: null };
  }
  const instances = [];
  for (const instance of listed.data) {
    const processingDate = instance.attributes?.processingDate;
    if (!processingDate) continue;
    const segments = await listSegments(token, instance.id);
    if (segments.truncated) return { complete: false, metrics: null };
    const summaries = [];
    let complete = true;
    if (!segments.data.length) complete = false;
    for (const segment of segments.data) {
      const url = segment.attributes?.url;
      if (!url) {
        complete = false;
        continue;
      }
      try {
        const text = await downloadSignedReport(url);
        summaries.push(summarizeAnalyticsCsv(text));
      } catch (err) {
        complete = false;
        errors.push({ id: "analytics_segment", status: null, message: err.message });
      }
    }
    instances.push({ processingDate, complete, summaries });
  }
  const metrics = combineAnalyticsInstances(instances, window, { finalizedLagDays });
  return { complete: metrics.complete, metrics };
}

async function listInstances(token, reportId, window) {
  const listed = await ascGetAll(
    token,
    `/v1/analyticsReports/${reportId}/instances?filter[granularity]=DAILY&limit=200`,
    { maxPages: 5 }
  );
  const start = isoDate(addUtcDays(new Date(`${window.start}T00:00:00.000Z`), -2));
  const end = isoDate(addUtcDays(new Date(`${window.end}T00:00:00.000Z`), 5));
  return {
    truncated: listed.truncated,
    data: listed.data.filter((item) => {
      const date = item.attributes?.processingDate;
      return Boolean(date) && date >= start && date <= end;
    }),
  };
}

async function listSegments(token, instanceId) {
  const listed = await ascGetAll(
    token,
    `/v1/analyticsReportInstances/${instanceId}/segments?limit=200`,
    { maxPages: 5 }
  );
  return listed;
}

async function collectRevenueCat({ env, window, issues }) {
  const config = readRevenueCatConfig(env);
  if (config.misconfigured || config.missing.length) {
    issues.push(...revenueCatIssue(config));
    return {
      signals: emptyRevenueCatSignals(),
      section: {
        status: config.misconfigured ? "misconfigured" : "missing_secrets",
        missing_secrets: config.missing,
        project_id_configured: Boolean(config.projectId),
        notice: config.misconfigured ? misconfiguredKeyNotice() : missingSecretNotice(config.missing),
        overview: [],
        chart_errors: {},
      },
    };
  }

  const signals = emptyRevenueCatSignals();
  const chartErrors = {};
  let authFailed = false;
  const issuesBefore = issues.length;

  try {
    const body = await rcGet(
      config.key,
      `/v2/projects/${encodeURIComponent(config.projectId)}/metrics/overview?currency=USD`
    );
    const overview = parseOverviewMetrics(body);
    signals.overview = overview;
  } catch (err) {
    chartErrors.overview = err.message;
    authFailed = err.status === 401 || err.status === 403;
    issues.push({
      id: "revenuecat_overview",
      kind: permissionKind(err),
      detail: authFailed ? `${err.message} Later RevenueCat calls were skipped.` : err.message,
      fields: authFailed
        ? revenueCatFields()
        : ["gross_mrr", "active_trials", "active_paid_subscriptions", "arppu", "arr"],
    });
  }

  if (!authFailed) {
    signals.revenue.gross = await revenueMetric(config, window, "revenue", issues, chartErrors);
    signals.revenue.proceeds = await revenueMetric(config, window, "proceeds", issues, chartErrors);
    for (const spec of CHART_SPECS) {
      signals.charts[spec.signal] = await loadChart(config, window, spec, issues, chartErrors);
    }
  }

  const status = authFailed
    ? "error"
    : issues.length > issuesBefore || Object.keys(chartErrors).length
      ? "partial"
      : "ok";
  return {
    signals,
    section: {
      status,
      missing_secrets: [],
      project_id_configured: true,
      notice:
        status === "ok"
          ? "RevenueCat secret key and project id are configured."
          : "RevenueCat is configured, but one or more calls failed. Failed metrics are null, not zero. App Store Connect KPIs are still in this report.",
      overview: signals.overview.list,
      chart_errors: chartErrors,
    },
  };
}

async function revenueMetric(config, window, revenueType, issues, chartErrors) {
  const params = new URLSearchParams({
    start_date: window.start,
    end_date: window.end,
    currency: "USD",
    revenue_type: revenueType,
  });
  const fields =
    revenueType === "proceeds"
      ? ["period_net_proceeds"]
      : ["period_gross_revenue", "arppu", "estimated_ltv"];
  try {
    const body = await rcGet(
      config.key,
      `/v2/projects/${encodeURIComponent(config.projectId)}/metrics/revenue?${params}`
    );
    if (typeof body?.value !== "number") {
      issues.push({
        id: `revenuecat_revenue_${revenueType}`,
        kind: "unavailable",
        detail: `RevenueCat revenue metric (${revenueType}) returned no numeric value.`,
        fields,
      });
      return null;
    }
    return body.value;
  } catch (err) {
    chartErrors[`revenue_${revenueType}`] = err.message;
    issues.push({
      id: `revenuecat_revenue_${revenueType}`,
      kind: permissionKind(err),
      detail: err.message,
      fields,
    });
    return null;
  }
}

function chartPath(projectId, spec, window, segment) {
  const params = new URLSearchParams({
    start_date: window.start,
    end_date: window.end,
    currency: "USD",
  });
  if (spec.mode !== "retention") params.set("resolution", "0");
  if (segment) params.set("segment", segment);
  return `/v2/projects/${encodeURIComponent(projectId)}/charts/${encodeURIComponent(spec.name)}?${params}`;
}

async function loadChart(config, window, spec, issues, chartErrors) {
  const fields = CHART_FIELDS[spec.signal] || [];
  try {
    let segment = null;
    if (spec.segment) {
      try {
        const options = await rcGet(
          config.key,
          `/v2/projects/${encodeURIComponent(config.projectId)}/charts/${encodeURIComponent(spec.name)}/options`
        );
        segment = findProductSegmentId(options);
      } catch (err) {
        if (err.status === 401 || err.status === 403) throw err;
        segment = null;
      }
      const wanted = planFields(spec.signal);
      if (!segment && wanted.length) {
        issues.push({
          id: `revenuecat_chart_${spec.name}_segment`,
          kind: "unavailable",
          detail: `RevenueCat chart ${spec.name} did not offer a product segment. Per-plan values for that chart stay null.`,
          fields: wanted,
        });
      }
    }
    let body;
    try {
      body = await rcGet(config.key, chartPath(config.projectId, spec, window, segment));
    } catch (err) {
      if (segment && err.status === 400) {
        body = await rcGet(config.key, chartPath(config.projectId, spec, window, null));
        const wanted = planFields(spec.signal);
        if (wanted.length) {
          issues.push({
            id: `revenuecat_chart_${spec.name}_segment`,
            kind: "unavailable",
            detail: `RevenueCat rejected segment "${segment}" on chart ${spec.name}. Per-plan values from that chart stay null.`,
            fields: wanted,
          });
        }
      } else {
        throw err;
      }
    }
    const parsed = parseChartBody(body);
    const noPoints =
      parsed.latest == null &&
      parsed.total == null &&
      !(parsed.retention?.cohorts?.length);
    if (noPoints) {
      issues.push({
        id: `revenuecat_chart_${spec.name}_empty`,
        kind: "unavailable",
        detail: `RevenueCat chart ${spec.name} returned no data points for ${window.start}–${window.end}. Related metrics stay null rather than zero.`,
        fields,
      });
    }
    return parsed;
  } catch (err) {
    chartErrors[spec.name] = err.message;
    issues.push({
      id: `revenuecat_chart_${spec.name}`,
      kind: permissionKind(err),
      detail: err.message,
      fields,
    });
    return null;
  }
}
