/**
 * WL - Finance KPI contract.
 * A missing secret, permission, or unlabeled measure becomes null.
 * Zero is kept only when the API or report actually returned zero.
 * paid_acquisition_spend is the no-paid-spend guardrail and is always 0.
 */

import {
  APPLE_SMALL_BUSINESS_KEEP_RATE,
  emptyPlanMap,
  FINANCE_KEYS,
  matchProductId,
  PLAN_IDS,
} from "./catalog.mjs";
import { overviewValue } from "./parse.mjs";

export function roundMoney(value) {
  return Math.round(value * 100) / 100;
}

export function missingSecretNotice(missing) {
  const names = missing.map((name) => `\`${name}\``).join(" and ");
  return (
    `Missing GitHub Actions secret(s) ${names}. RevenueCat KPIs are null, not zero. ` +
    "Add them in GitHub → Settings → Secrets and variables → Actions → New repository secret. " +
    "`REVENUECAT_API_KEY` must be a secret key (`sk_…`) with `charts_metrics:overview:read` and " +
    "`charts_metrics:charts:read` — not the public `appl_` SDK key in FitLog/Info.plist. " +
    "`REVENUECAT_PROJECT_ID` is the RevenueCat project id (`proj…`)."
  );
}

export function misconfiguredKeyNotice() {
  return (
    "`REVENUECAT_API_KEY` is set but starts with `appl_`, which is the public SDK key from FitLog/Info.plist. " +
    "Charts and overview need a secret key (`sk_…`) created in RevenueCat → Project settings → API keys, " +
    "with `charts_metrics:overview:read` and `charts_metrics:charts:read`. " +
    "Store that secret as the GitHub Actions secret `REVENUECAT_API_KEY`. RevenueCat KPIs are null, not zero."
  );
}

function seriesMatching(chart, pattern) {
  if (!chart?.series) return null;
  return chart.series.find((item) => pattern.test(item.name)) ?? null;
}

function monthRate(cohort, month) {
  if (!cohort?.rates) return null;
  const pattern = new RegExp(`^(month|m)\\s*0*${month}$`, "i");
  const key = Object.keys(cohort.rates).find((name) => pattern.test(name.trim()));
  return key ? cohort.rates[key] : null;
}

function latestCohortRate(cohorts, month, segmentTest) {
  const rows = (cohorts || []).filter(
    (cohort) => segmentTest(cohort.segment) && monthRate(cohort, month) != null
  );
  rows.sort((a, b) => String(b.label).localeCompare(String(a.label)));
  return rows.length ? monthRate(rows[0], month) : null;
}

function productSegmentTest(productId) {
  return (segment) => matchProductId(segment) === productId;
}

function overallSegmentTest(segment) {
  return segment == null || segment === "" || /^total$/i.test(String(segment));
}

function planValue(chart, productId, key) {
  if (!chart?.segmented || !chart.byProduct) return null;
  const entry = chart.byProduct[productId];
  if (!entry) return null;
  return entry[key] ?? null;
}

function fillPlanMap(chart, key) {
  const map = emptyPlanMap();
  if (!chart?.segmented) return map;
  for (const id of PLAN_IDS) {
    map[id] = planValue(chart, id, key);
  }
  return map;
}

function ratio(numerator, denominator) {
  if (numerator == null || denominator == null) return null;
  if (denominator === 0) return null;
  return numerator / denominator;
}

function asPercentRatio(value) {
  if (value == null) return null;
  if (value >= 0 && value <= 1) return value;
  if (value > 1 && value <= 100) return value / 100;
  return null;
}

/**
 * @param {object} signals Normalized ASC + RevenueCat observations.
 * @param {{ asOf: string, lookbackDays: number }} meta
 */
export function assembleFinance(signals, meta) {
  const rc = signals.revenueCat;
  const store = signals.appStore;
  const overview = rc.overview?.byId || {};
  const charts = rc.charts || {};
  const issues = (signals.issues || []).map((issue) => ({
    ...issue,
    fields: [...(issue.fields || [])],
  }));

  const fieldSources = {};
  const fieldNotes = {};

  const grossFromChart = charts.mrr?.latest ?? null;
  const grossFromOverview = overviewValue(overview, "mrr", "gross_mrr");
  const gross_mrr = grossFromChart ?? grossFromOverview;
  fieldSources.gross_mrr = grossFromChart != null || grossFromOverview != null ? "revenuecat" : "missing";
  fieldNotes.gross_mrr =
    "RevenueCat v2 chart `mrr` latest snapshot, otherwise overview metric `mrr`. Null when RevenueCat is not configured or the call failed.";

  const net_mrr = gross_mrr == null ? null : roundMoney(gross_mrr * APPLE_SMALL_BUSINESS_KEEP_RATE);
  fieldSources.net_mrr = gross_mrr == null ? "missing" : "derived";
  fieldNotes.net_mrr =
    "Derived as gross_mrr × 0.85 (Apple Small Business Program, 15% fee). Null when gross_mrr is null. This is not RevenueCat proceeds.";

  const arrFromChart = charts.arr?.latest ?? null;
  const arrFromOverview = overviewValue(overview, "arr");
  let arr = arrFromChart ?? arrFromOverview;
  let arrSource = arr != null ? "revenuecat" : "missing";
  if (arr == null && gross_mrr != null) {
    arr = roundMoney(gross_mrr * 12);
    arrSource = "derived";
  }
  fieldSources.arr = arrSource;
  fieldNotes.arr =
    arrSource === "derived"
      ? "Derived as gross_mrr × 12 because the RevenueCat `arr` chart did not return a value."
      : "RevenueCat v2 chart `arr` latest snapshot, otherwise overview `arr`, otherwise gross_mrr × 12.";

  const period_gross_revenue = rc.revenue?.gross ?? null;
  fieldSources.period_gross_revenue = period_gross_revenue == null ? "missing" : "revenuecat";
  fieldNotes.period_gross_revenue =
    "RevenueCat v2 GET /v2/projects/{id}/metrics/revenue?revenue_type=revenue for the lookback window. The 28-day overview revenue figure is not substituted.";

  let period_net_proceeds = rc.revenue?.proceeds ?? null;
  let proceedsSource = period_net_proceeds == null ? "missing" : "revenuecat";
  if (period_net_proceeds == null && store.salesProceeds != null) {
    period_net_proceeds = roundMoney(store.salesProceeds);
    proceedsSource = "app_store_connect";
  }
  fieldSources.period_net_proceeds = proceedsSource;
  fieldNotes.period_net_proceeds =
    proceedsSource === "app_store_connect"
      ? "ASC salesReports SUMMARY, Units × per-unit Developer Proceeds, USD only, for every completed day in the lookback window. A partial window is not used."
      : "RevenueCat v2 GET /metrics/revenue?revenue_type=proceeds. Falls back to a complete USD ASC sales window only when that total was calculated.";

  const refundCountSeries = seriesMatching(charts.refunds, /count|transaction|number of refund/i);
  const refundAmountSeries = seriesMatching(charts.refunds, /revenue|amount|proceeds/i);
  let refund_count = refundCountSeries?.total ?? null;
  let refund_amount = refundAmountSeries?.total ?? null;
  let refundCountSource = refund_count == null ? "missing" : "revenuecat";
  let refundAmountSource = refund_amount == null ? "missing" : "revenuecat";
  if (refund_count == null && store.salesRefundUnits != null) {
    refund_count = store.salesRefundUnits;
    refundCountSource = "app_store_connect";
  }
  if (refund_amount == null && store.salesRefundProceeds != null) {
    refund_amount = roundMoney(store.salesRefundProceeds);
    refundAmountSource = "app_store_connect";
  }
  fieldSources.refund_count = refundCountSource;
  fieldSources.refund_amount = refundAmountSource;
  fieldNotes.refund_count =
    "RevenueCat v2 chart `refunds` transaction-count series, otherwise negative Units on a complete ASC sales window. Unlabeled chart series are not guessed.";
  fieldNotes.refund_amount =
    "RevenueCat v2 chart `refunds` revenue series, otherwise the absolute value of Units × per-unit Developer Proceeds on refund rows, USD only.";

  const active_subscribers_by_plan = fillPlanMap(charts.actives, "latest");
  const lifetimeActive = planValue(charts.nonSubscription, "workoutlogai_premium_lifetime", "latest");
  if (
    active_subscribers_by_plan.workoutlogai_premium_lifetime == null &&
    lifetimeActive != null
  ) {
    active_subscribers_by_plan.workoutlogai_premium_lifetime = lifetimeActive;
  }
  fieldSources.active_subscribers_by_plan = PLAN_IDS.some((id) => active_subscribers_by_plan[id] != null)
  ? "revenuecat"
  : "missing";
  fieldNotes.active_subscribers_by_plan =
    "RevenueCat v2 chart `actives` segmented by App Store product id. A product with no segment is null, not 0. Lifetime uses that segment or `non-subscription_purchases` when the actives chart omits it.";

  const new_paid_by_plan = fillPlanMap(charts.activesNew, "total");
  const lifetimeNew = planValue(charts.nonSubscription, "workoutlogai_premium_lifetime", "total");
  if (new_paid_by_plan.workoutlogai_premium_lifetime == null && lifetimeNew != null) {
    new_paid_by_plan.workoutlogai_premium_lifetime = lifetimeNew;
  }
  fieldSources.new_paid_by_plan = PLAN_IDS.some((id) => new_paid_by_plan[id] != null)
  ? "revenuecat"
  : "missing";
  fieldNotes.new_paid_by_plan =
    "RevenueCat v2 chart `actives_new` totals in the lookback window, by product id. Lifetime falls back to `non-subscription_purchases` for that product id.";

  const lifetimeFromChart = planValue(charts.nonSubscription, "workoutlogai_premium_lifetime", "total");
  let lifetimePeriod = lifetimeFromChart;
  let lifetimeSource = lifetimePeriod == null ? "missing" : "revenuecat";
  if (lifetimePeriod == null && store.sawLifetimeSku) {
    lifetimePeriod = store.lifetimeUnits;
    lifetimeSource = "app_store_connect";
  }
  const lifetimeCumulative = rc.lifetimeCumulative ?? null;
  const lifetime_units_sold =
    lifetimePeriod == null && lifetimeCumulative == null
      ? null
      : { period: lifetimePeriod, cumulative: lifetimeCumulative };
  fieldSources.lifetime_units_sold = lifetime_units_sold == null ? "missing" : lifetimeSource;
  fieldNotes.lifetime_units_sold =
    "period is RevenueCat `non-subscription_purchases` for workoutlogai_premium_lifetime, otherwise ASC sales rows whose SKU is that product id. cumulative stays null until an all-time source exists. The whole field is null when neither number was observed. Omitted sales rows are not treated as zero.";

  const first_time_downloads = store.firstTimeDownloads ?? null;
  fieldSources.first_time_downloads = first_time_downloads == null ? "missing" : "app_store_connect";
  fieldNotes.first_time_downloads =
    "ASC Analytics report App Store Downloads, Download Type = First-time. Sales SUMMARY app units are not substituted, because they mix redownloads.";

  const trialsFromChart = charts.trialsNew?.total ?? null;
  const trials_started = trialsFromChart;
  fieldSources.trials_started = trials_started == null ? "missing" : "revenuecat";
  fieldNotes.trials_started =
    "RevenueCat v2 chart `trials_new` summed over the lookback window. A snapshot of active trials is not used here.";

  const activeFromOverview = overviewValue(overview, "active_trials");
  const activeFromChart = charts.trials?.latest ?? null;
  const active_trials = activeFromChart ?? activeFromOverview;
  fieldSources.active_trials = active_trials == null ? "missing" : "revenuecat";
  fieldNotes.active_trials =
    "RevenueCat v2 chart `trials` latest snapshot, otherwise overview metric `active_trials`.";

  const conversionSeries = seriesMatching(charts.trialConversion, /conversion|converted|paying/i);
  const trial_to_paid_conversions =
    conversionSeries?.total ?? (charts.trialConversion?.series?.length === 1 ? charts.trialConversion.total : null);
  fieldSources.trial_to_paid_conversions =
    trial_to_paid_conversions == null ? "missing" : "revenuecat";
  fieldNotes.trial_to_paid_conversions =
    "RevenueCat v2 chart `trial_conversion` converted-to-paying total for the window.";

  const rateFromChart = asPercentRatio(charts.trialConversionRate?.latest ?? null);
  let trial_to_paid_rate = rateFromChart;
  let trialRateSource = trial_to_paid_rate == null ? "missing" : "revenuecat";
  if (trial_to_paid_rate == null && trials_started != null && trials_started > 0 && trial_to_paid_conversions != null) {
    trial_to_paid_rate = trial_to_paid_conversions / trials_started;
    trialRateSource = "derived";
  }
  fieldSources.trial_to_paid_rate = trialRateSource;
  fieldNotes.trial_to_paid_rate =
    "RevenueCat v2 chart `trial_conversion_rate` (ratio 0–1, or a percent that is scaled down). Otherwise trial_to_paid_conversions / trials_started when trials_started > 0. Null when the denominator is missing or zero.";

  const download_to_trial_rate = ratio(trials_started, first_time_downloads);
  fieldSources.download_to_trial_rate = download_to_trial_rate == null ? "missing" : "derived";
  fieldNotes.download_to_trial_rate =
    "Derived as trials_started / first_time_downloads when both are numbers and downloads > 0. Missing inputs stay null and are not treated as zero.";

  const paidFromOverview = overviewValue(
    overview,
    "active_subscriptions",
    "active_subscribers",
    "actives",
    "active_paid_subscriptions"
  );
  let paidFromChart = charts.actives?.latest ?? null;
  if (paidFromChart == null) {
    const monthly = active_subscribers_by_plan.workoutlogai_premium_monthly;
    const annual = active_subscribers_by_plan.workoutlogai_premium_annual;
    if (monthly != null && annual != null) paidFromChart = monthly + annual;
  }
  const active_paid_subscriptions = paidFromChart ?? paidFromOverview;
  fieldSources.active_paid_subscriptions =
    active_paid_subscriptions == null ? "missing" : "revenuecat";
  fieldNotes.active_paid_subscriptions =
    "RevenueCat v2 chart `actives` latest total. If the chart has no total column, monthly plus annual active subscribers (lifetime excluded). Otherwise an overview active-subscription metric.";

  const churnedSeries = seriesMatching(charts.churn, /churned subscriptions|expired subscriptions|^expired$/i);
  let churned_subscriptions = churnedSeries?.total ?? null;
  if (
    churned_subscriptions == null &&
    charts.churn?.series?.length === 1 &&
    charts.churn.total != null &&
    charts.churn.total > 1
  ) {
    churned_subscriptions = charts.churn.total;
  }
  fieldSources.churned_subscriptions = churned_subscriptions == null ? "missing" : "revenuecat";
  fieldNotes.churned_subscriptions =
    "RevenueCat v2 chart `churn` subscription-count series. A single unlabeled rate series is not treated as a count.";

  const churnRateSeries = seriesMatching(charts.churn, /rate/i);
  let logo_churn_rate = asPercentRatio(churnRateSeries?.latest ?? null);
  let logoSource = logo_churn_rate == null ? "missing" : "revenuecat";
  if (
    logo_churn_rate == null &&
    charts.churn?.series?.length === 1 &&
    charts.churn.latest != null &&
    charts.churn.latest <= 1
  ) {
    logo_churn_rate = charts.churn.latest;
    logoSource = "revenuecat";
  }
  if (
    logo_churn_rate == null &&
    churned_subscriptions != null &&
    active_paid_subscriptions != null &&
    active_paid_subscriptions + churned_subscriptions > 0
  ) {
    logo_churn_rate = churned_subscriptions / (active_paid_subscriptions + churned_subscriptions);
    logoSource = "derived";
  }
  fieldSources.logo_churn_rate = logoSource;
  fieldNotes.logo_churn_rate =
    logoSource === "derived"
      ? "Derived as churned_subscriptions / (active_paid_subscriptions + churned_subscriptions). The churn chart did not return a rate."
      : "RevenueCat v2 chart `churn` rate series. Otherwise derived from churned and active counts when both exist.";

  const revenueRateSeries = seriesMatching(charts.mrrMovement, /revenue churn|mrr churn|churn rate/i);
  const churnedMrrSeries = seriesMatching(charts.mrrMovement, /churned mrr|contraction/i);
  let revenue_churn_rate = asPercentRatio(revenueRateSeries?.latest ?? null);
  let revenueChurnSource = revenue_churn_rate == null ? "missing" : "revenuecat";
  if (
    revenue_churn_rate == null &&
    churnedMrrSeries?.total != null &&
    gross_mrr != null &&
    gross_mrr > 0
  ) {
    revenue_churn_rate = Math.abs(churnedMrrSeries.total) / gross_mrr;
    revenueChurnSource = "derived";
  }
  fieldSources.revenue_churn_rate = revenueChurnSource;
  fieldNotes.revenue_churn_rate =
    revenueChurnSource === "derived"
      ? "Derived as abs(churned MRR from chart `mrr_movement`) / gross_mrr."
      : "RevenueCat v2 chart `mrr_movement` churn-rate series, otherwise churned MRR / gross_mrr when both exist.";

  const cohorts = charts.retention?.retention?.cohorts || [];
  const renewal_rate_by_plan = emptyPlanMap();
  renewal_rate_by_plan.workoutlogai_premium_monthly = latestCohortRate(
    cohorts,
    1,
    productSegmentTest("workoutlogai_premium_monthly")
  );
  renewal_rate_by_plan.workoutlogai_premium_annual = latestCohortRate(
    cohorts,
    12,
    productSegmentTest("workoutlogai_premium_annual")
  );
  fieldSources.renewal_rate_by_plan =
    renewal_rate_by_plan.workoutlogai_premium_monthly != null ||
    renewal_rate_by_plan.workoutlogai_premium_annual != null
      ? "revenuecat"
      : "missing";
  fieldNotes.renewal_rate_by_plan =
    "Monthly uses RevenueCat `subscription_retention` Month 1 on workoutlogai_premium_monthly. Annual uses Month 12 on workoutlogai_premium_annual. Lifetime is always null because that product does not renew; that null is not a missing secret.";

  const m2_paid_retention = latestCohortRate(cohorts, 2, overallSegmentTest);
  const m3_paid_retention = latestCohortRate(cohorts, 3, overallSegmentTest);
  const m12_annual_renewal_rate = latestCohortRate(
    cohorts,
    12,
    productSegmentTest("workoutlogai_premium_annual")
  );
  fieldSources.m2_paid_retention = m2_paid_retention == null ? "missing" : "revenuecat";
  fieldSources.m3_paid_retention = m3_paid_retention == null ? "missing" : "revenuecat";
  fieldSources.m12_annual_renewal_rate = m12_annual_renewal_rate == null ? "missing" : "revenuecat";
  fieldNotes.m2_paid_retention =
    "RevenueCat v2 chart `subscription_retention`, most recent unsegmented (or Total) cohort, period labeled Month 2. Ratio 0–1.";
  fieldNotes.m3_paid_retention =
    "Same chart, period labeled Month 3. Null when the chart, the period label, or permission is missing.";
  fieldNotes.m12_annual_renewal_rate =
    "Month 12 retention on the workoutlogai_premium_annual segment only. An unsegmented Month 12 mix of monthly and annual is not used.";

  const arppuFromOverview = overviewValue(overview, "arppu", "revenue_per_paying_customer");
  let arppu = arppuFromOverview;
  let arppuSource = arppu == null ? "missing" : "revenuecat";
  if (arppu == null && period_gross_revenue != null && active_paid_subscriptions != null && active_paid_subscriptions > 0) {
    arppu = period_gross_revenue / active_paid_subscriptions;
    arppuSource = "derived";
  }
  fieldSources.arppu = arppuSource;
  fieldNotes.arppu =
    arppuSource === "derived"
      ? "Derived as period_gross_revenue / active_paid_subscriptions. Overview had no ARPPU metric."
      : "RevenueCat overview metric `arppu` when present, otherwise period_gross_revenue / active_paid_subscriptions.";

  const ltvFromChart = charts.ltv?.latest ?? null;
  let estimated_ltv = ltvFromChart;
  let ltvSource = estimated_ltv == null ? "missing" : "revenuecat";
  if (estimated_ltv == null && arppu != null && logo_churn_rate != null && logo_churn_rate > 0) {
    estimated_ltv = arppu / logo_churn_rate;
    ltvSource = "derived";
  }
  fieldSources.estimated_ltv = ltvSource;
  fieldNotes.estimated_ltv =
    ltvSource === "derived"
      ? "Rough steady-state estimate: arppu / logo_churn_rate. Not RevenueCat cohort LTV. Null when churn rate is missing or zero."
      : "RevenueCat v2 chart `ltv_per_paying_customer` latest value, otherwise arppu / logo_churn_rate when churn rate > 0.";

  const paid_acquisition_spend = 0;
  fieldSources.paid_acquisition_spend = "guardrail";
  fieldNotes.paid_acquisition_spend =
    "Guardrail constant 0. Workout Log AI does not buy paid acquisition. This zero is not an ads-platform measurement, and it is not used as a stand-in for any other missing metric.";

  const financeValues = {
    gross_mrr,
    net_mrr,
    arr,
    period_gross_revenue,
    period_net_proceeds,
    refund_count,
    refund_amount,
    active_subscribers_by_plan,
    new_paid_by_plan,
    lifetime_units_sold,
    first_time_downloads,
    trials_started,
    active_trials,
    trial_to_paid_conversions,
    trial_to_paid_rate,
    download_to_trial_rate,
    active_paid_subscriptions,
    churned_subscriptions,
    logo_churn_rate,
    revenue_churn_rate,
    renewal_rate_by_plan,
    m2_paid_retention,
    m3_paid_retention,
    m12_annual_renewal_rate,
    arppu,
    estimated_ltv,
    paid_acquisition_spend,
  };

  if (estimated_ltv == null && charts.ltv) {
    issues.push({
      id: "estimated_ltv",
      kind: "unavailable",
      detail:
        "RevenueCat chart ltv_per_paying_customer had no usable value, and arppu / logo_churn_rate could not be derived. Derivation needs both numbers and a churn rate above zero. estimated_ltv is null.",
      fields: ["estimated_ltv"],
    });
  }

  const retentionGaps = [];
  if (m2_paid_retention == null) retentionGaps.push("m2_paid_retention");
  if (m3_paid_retention == null) retentionGaps.push("m3_paid_retention");
  if (m12_annual_renewal_rate == null) retentionGaps.push("m12_annual_renewal_rate");
  if (
    renewal_rate_by_plan.workoutlogai_premium_monthly == null ||
    renewal_rate_by_plan.workoutlogai_premium_annual == null
  ) {
    retentionGaps.push("renewal_rate_by_plan");
  }
  if (charts.retention && retentionGaps.length) {
    issues.push({
      id: "revenuecat_subscription_retention_periods",
      kind: "unavailable",
      detail:
        "subscription_retention did not include a labeled Month 2, Month 3, or annual-product Month 12 measure. Unsegmented Month 12 is not copied into m12_annual_renewal_rate. Missing periods stay null.",
      fields: retentionGaps,
    });
  }

  if (lifetime_units_sold && lifetime_units_sold.cumulative == null) {
    issues.push({
      id: "lifetime_units_cumulative",
      kind: "unavailable",
      fields: ["lifetime_units_sold.cumulative"],
      detail:
        "period lifetime units were observed, but no all-time cumulative total is exposed by the RevenueCat charts called or by the daily ASC sales report. cumulative is null so it is not stored as zero.",
    });
  }

  const missing_sources = pruneIssues(issues, financeValues);

  const finance = {};
  for (const key of FINANCE_KEYS) {
    if (key === "as_of_utc") finance.as_of_utc = meta.asOf;
    else if (key === "lookback_days") finance.lookback_days = meta.lookbackDays;
    else if (key === "missing_sources") finance.missing_sources = missing_sources;
    else finance[key] = financeValues[key];
  }

  fieldSources.as_of_utc = "report";
  fieldSources.lookback_days = "report";
  fieldSources.missing_sources = "report";
  fieldNotes.as_of_utc = "UTC timestamp when this report was built.";
  fieldNotes.lookback_days = "Inclusive lookback window length, in days. Default 7. Clamped to 1–31.";
  fieldNotes.missing_sources =
    "Every secret, permission, or unlabeled response that left a metric null. Empty when nothing is missing. Never used to hide a real zero.";

  return { finance, field_sources: fieldSources, field_notes: fieldNotes, missing_sources };
}

function valueMissing(field, value) {
  if (field === "renewal_rate_by_plan") {
    return (
      value.workoutlogai_premium_monthly == null ||
      value.workoutlogai_premium_annual == null
    );
  }
  if (field === "active_subscribers_by_plan" || field === "new_paid_by_plan") {
    return PLAN_IDS.some((id) => value?.[id] == null);
  }
  if (field === "paid_acquisition_spend" || field === "as_of_utc" || field === "lookback_days") {
    return false;
  }
  return value == null;
}

function pruneIssues(issues, values) {
  const merged = new Map();
  for (const issue of issues) {
    const fields = (issue.fields || []).filter((field) => {
      if (field === "lifetime_units_sold.cumulative") {
        return values.lifetime_units_sold == null || values.lifetime_units_sold.cumulative == null;
      }
      const top = field.split(".")[0];
      if (!(top in values)) return true;
      return valueMissing(top, values[top]);
    });
    if (!fields.length) continue;
    const existing = merged.get(issue.id);
    if (!existing) {
      merged.set(issue.id, {
        id: issue.id,
        kind: issue.kind,
        detail: issue.detail,
        fields,
      });
    } else {
      for (const field of fields) {
        if (!existing.fields.includes(field)) existing.fields.push(field);
      }
    }
  }
  return [...merged.values()];
}

export function revenueCatIssue(config) {
  const issues = [];
  if (config.misconfigured) {
    issues.push({
      id: "REVENUECAT_API_KEY",
      kind: "secret",
      detail: misconfiguredKeyNotice(),
      fields: revenueCatFields(),
    });
  }
  const absent = config.missing.filter((name) => !(name === "REVENUECAT_API_KEY" && config.misconfigured));
  for (const name of absent) {
    issues.push({
      id: name,
      kind: "secret",
      detail: missingSecretNotice(absent),
      fields: revenueCatFields(),
    });
  }
  return issues;
}

export function revenueCatFields() {
  return [
    "gross_mrr",
    "net_mrr",
    "arr",
    "period_gross_revenue",
    "period_net_proceeds",
    "refund_count",
    "refund_amount",
    "active_subscribers_by_plan",
    "new_paid_by_plan",
    "lifetime_units_sold",
    "trials_started",
    "active_trials",
    "trial_to_paid_conversions",
    "trial_to_paid_rate",
    "download_to_trial_rate",
    "active_paid_subscriptions",
    "churned_subscriptions",
    "logo_churn_rate",
    "revenue_churn_rate",
    "renewal_rate_by_plan",
    "m2_paid_retention",
    "m3_paid_retention",
    "m12_annual_renewal_rate",
    "arppu",
    "estimated_ltv",
  ];
}
