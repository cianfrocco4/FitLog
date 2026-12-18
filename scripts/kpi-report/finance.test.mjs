import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { FINANCE_KEYS } from "./catalog.mjs";
import { assembleFinance, missingSecretNotice, revenueCatIssue } from "./finance.mjs";
import { renderMarkdown } from "./format.mjs";

const AS_OF = "2026-12-18T15:00:00.000Z";

function baseSignals(overrides = {}) {
  return {
    revenueCat: {
      overview: { byId: {} },
      charts: {},
      revenue: { gross: null, proceeds: null },
      lifetimeCumulative: null,
      ...(overrides.revenueCat || {}),
    },
    appStore: {
      firstTimeDownloads: null,
      salesRead: false,
      salesProceeds: null,
      salesRefundUnits: null,
      salesRefundProceeds: null,
      sawLifetimeSku: false,
      lifetimeUnits: null,
      ...(overrides.appStore || {}),
    },
    issues: overrides.issues || [],
  };
}

function reportFrom(assembled) {
  return {
    schema_version: 1,
    mode: "live",
    window: { start: "2026-12-11", end: "2026-12-18" },
    finance: assembled.finance,
    field_sources: assembled.field_sources,
    field_notes: assembled.field_notes,
    missing_sources: assembled.missing_sources,
    app_store_connect: {
      app: { name: "Workout Log AI", bundle_id: "com.acianfrocco.FitLog", id: "123" },
      live_version: { version: "1.0.2", state: "READY_FOR_SALE", platform: "IOS" },
      versions: [],
      ratings: {
        storefront_average: null,
        storefront_count: null,
        current_version_average: null,
        current_version_count: null,
        recent_review_count: null,
        recent_review_average: null,
      },
      reviews: [],
      apple_review_summaries: [],
      sales: { status: "skipped", app_units: null, update_units: null, proceeds: null },
      analytics: {
        status: "partial",
        impressions: null,
        product_page_views: null,
        first_time_downloads: null,
        crashes: null,
        sessions: null,
        crashes_per_1000_sessions: null,
      },
    },
    revenuecat: {
      status: "missing_secrets",
      missing_secrets: ["REVENUECAT_API_KEY", "REVENUECAT_PROJECT_ID"],
      notice: missingSecretNotice(["REVENUECAT_API_KEY", "REVENUECAT_PROJECT_ID"]),
      overview: [],
    },
  };
}

describe("assembleFinance missing RevenueCat", () => {
  it("uses null for unconfigured metrics and names the missing secrets", () => {
    const issues = revenueCatIssue({
      missing: ["REVENUECAT_API_KEY", "REVENUECAT_PROJECT_ID"],
      misconfigured: false,
    });
    issues.push({
      id: "app_store_connect_analytics",
      kind: "permission",
      detail: "ASC 403 GET /v1/apps/1/analyticsReportRequests: FORBIDDEN",
      fields: ["first_time_downloads", "download_to_trial_rate"],
    });
    const assembled = assembleFinance(baseSignals({ issues }), {
      asOf: AS_OF,
      lookbackDays: 7,
    });
    const finance = assembled.finance;

    assert.deepEqual(Object.keys(finance), FINANCE_KEYS);
    for (const key of FINANCE_KEYS) {
      if (["paid_acquisition_spend", "as_of_utc", "lookback_days", "missing_sources"].includes(key)) {
        continue;
      }
      if (key.endsWith("_by_plan")) {
        for (const value of Object.values(finance[key])) assert.equal(value, null);
      } else {
        assert.equal(finance[key], null, key);
      }
    }
    assert.equal(finance.paid_acquisition_spend, 0);
    assert.equal(finance.as_of_utc, AS_OF);
    assert.equal(finance.lookback_days, 7);
    assert.deepEqual(
      finance.active_subscribers_by_plan,
      {
        workoutlogai_premium_monthly: null,
        workoutlogai_premium_annual: null,
        workoutlogai_premium_lifetime: null,
      }
    );
    const ids = finance.missing_sources.map((source) => source.id);
    assert.ok(ids.includes("REVENUECAT_API_KEY"));
    assert.ok(ids.includes("REVENUECAT_PROJECT_ID"));
    assert.ok(ids.includes("app_store_connect_analytics"));
    assert.match(finance.missing_sources[0].detail, /REVENUECAT_API_KEY/);
    assert.match(finance.missing_sources[0].detail, /REVENUECAT_PROJECT_ID/);
    assert.equal(assembled.field_sources.paid_acquisition_spend, "guardrail");
    assert.equal(assembled.field_sources.gross_mrr, "missing");
    assert.equal(assembled.field_notes.net_mrr.includes("0.85"), true);

    const markdown = renderMarkdown(reportFrom(assembled));
    assert.match(markdown, /\| gross_mrr \| null \| missing \|/);
    assert.match(markdown, /\| paid_acquisition_spend \| \$0\.00 \| guardrail \|/);
    assert.doesNotMatch(markdown, /\| gross_mrr \| \$0\.00 \|/);
    assert.match(markdown, /REVENUECAT_API_KEY/);
    assert.match(markdown, /REVENUECAT_PROJECT_ID/);
    assert.match(markdown, /workoutlogai_premium_monthly/);
    assert.match(markdown, /workoutlogai_premium_annual/);
    assert.match(markdown, /workoutlogai_premium_lifetime/);
    assert.match(markdown, /null` is missing data/);
  });
});

describe("assembleFinance populated and derived fields", () => {
  it("keeps API zeros, derives net MRR, and does not guess unlabeled refunds", () => {
    const byProduct = {
      workoutlogai_premium_monthly: { latest: 10, total: 4 },
      workoutlogai_premium_annual: { latest: 0, total: 1 },
      workoutlogai_premium_lifetime: { latest: 2, total: 2 },
    };
    const assembled = assembleFinance(
      baseSignals({
        appStore: { firstTimeDownloads: 20 },
        revenueCat: {
          overview: { byId: { arppu: 9 } },
          revenue: { gross: 80, proceeds: 60 },
          charts: {
            mrr: { latest: 100, total: 100, series: [{ name: "value", latest: 100, total: 100 }], segmented: false },
            arr: { latest: 1200, total: 1200, series: [{ name: "value", latest: 1200, total: 1200 }], segmented: false },
            trialsNew: { latest: 2, total: 8, series: [{ name: "value", latest: 2, total: 8 }], segmented: false },
            trials: { latest: 5, total: 5, series: [{ name: "value", latest: 5, total: 5 }], segmented: false },
            actives: { latest: null, total: null, series: [], byProduct, segmented: true },
            activesNew: { latest: 1, total: 7, series: [], byProduct, segmented: true },
            trialConversion: {
              latest: null,
              total: null,
              series: [{ name: "Converted to paying", latest: 1, total: 2 }],
              segmented: false,
            },
            trialConversionRate: { latest: 0.4, total: 0.4, series: [{ name: "value", latest: 0.4, total: 0.4 }], segmented: false },
            churn: {
              latest: null,
              total: null,
              series: [
                { name: "Churned subscriptions", latest: 4, total: 4 },
                { name: "Churn rate", latest: 0.05, total: 0.05 },
              ],
              segmented: false,
            },
            mrrMovement: {
              latest: null,
              total: null,
              series: [{ name: "Churned MRR", latest: 15, total: 15 }],
              segmented: false,
            },
            refunds: {
              latest: null,
              total: null,
              series: [
                { name: "Refunded transactions", latest: 1, total: 2 },
                { name: "Refunded revenue", latest: 5, total: 11.5 },
              ],
              segmented: false,
            },
            nonSubscription: { latest: 2, total: 2, series: [], byProduct, segmented: true },
            ltv: { latest: 40, total: 40, series: [{ name: "value", latest: 40, total: 40 }], segmented: false },
            retention: {
              latest: null,
              total: null,
              series: [],
              segmented: true,
              retention: {
                cohorts: [
                  { label: "2026-01", segment: null, rates: { "Month 2": 0.7, "Month 3": 0.6, "Month 12": 0.2 } },
                  { label: "2026-01", segment: "workoutlogai_premium_monthly", rates: { "Month 1": 0.8 } },
                  { label: "2026-01", segment: "workoutlogai_premium_annual", rates: { "Month 12": 0.5 } },
                ],
              },
            },
          },
        },
      }),
      { asOf: AS_OF, lookbackDays: 7 }
    );
    const finance = assembled.finance;
    assert.equal(finance.gross_mrr, 100);
    assert.equal(finance.net_mrr, 85);
    assert.equal(assembled.field_sources.net_mrr, "derived");
    assert.equal(finance.arr, 1200);
    assert.equal(assembled.field_sources.arr, "revenuecat");
    assert.equal(finance.period_gross_revenue, 80);
    assert.equal(finance.period_net_proceeds, 60);
    assert.equal(finance.refund_count, 2);
    assert.equal(finance.refund_amount, 11.5);
    assert.equal(finance.active_subscribers_by_plan.workoutlogai_premium_monthly, 10);
    assert.equal(finance.active_subscribers_by_plan.workoutlogai_premium_annual, 0);
    assert.equal(finance.active_subscribers_by_plan.workoutlogai_premium_lifetime, 2);
    assert.equal(finance.new_paid_by_plan.workoutlogai_premium_monthly, 4);
    assert.equal(finance.new_paid_by_plan.workoutlogai_premium_annual, 1);
    assert.equal(finance.lifetime_units_sold.period, 2);
    assert.equal(finance.lifetime_units_sold.cumulative, null);
    assert.equal(finance.first_time_downloads, 20);
    assert.equal(finance.trials_started, 8);
    assert.equal(finance.active_trials, 5);
    assert.equal(finance.trial_to_paid_conversions, 2);
    assert.equal(finance.trial_to_paid_rate, 0.4);
    assert.equal(assembled.field_sources.trial_to_paid_rate, "revenuecat");
    assert.equal(finance.download_to_trial_rate, 0.4);
    assert.equal(finance.active_paid_subscriptions, 10);
    assert.equal(finance.churned_subscriptions, 4);
    assert.equal(finance.logo_churn_rate, 0.05);
    assert.equal(finance.revenue_churn_rate, 0.15);
    assert.equal(finance.renewal_rate_by_plan.workoutlogai_premium_monthly, 0.8);
    assert.equal(finance.renewal_rate_by_plan.workoutlogai_premium_annual, 0.5);
    assert.equal(finance.renewal_rate_by_plan.workoutlogai_premium_lifetime, null);
    assert.equal(finance.m2_paid_retention, 0.7);
    assert.equal(finance.m3_paid_retention, 0.6);
    assert.equal(finance.m12_annual_renewal_rate, 0.5);
    assert.notEqual(finance.m12_annual_renewal_rate, 0.2);
    assert.equal(finance.arppu, 9);
    assert.equal(finance.estimated_ltv, 40);
    assert.equal(finance.paid_acquisition_spend, 0);
    assert.ok(finance.missing_sources.some((source) => source.id === "lifetime_units_cumulative"));
    assert.equal(finance.missing_sources.some((source) => source.fields?.includes("gross_mrr")), false);
  });

  it("derives ARR, rates, and ASC proceeds only when the preferred source is absent", () => {
    const assembled = assembleFinance(
      baseSignals({
        appStore: {
          firstTimeDownloads: 0,
          salesRead: true,
          salesProceeds: 12.5,
          salesRefundUnits: 1,
          salesRefundProceeds: 3,
          sawLifetimeSku: false,
          lifetimeUnits: null,
        },
        revenueCat: {
          overview: { byId: { mrr: 10 } },
          revenue: { gross: 30, proceeds: null },
          charts: {
            trialsNew: { latest: 0, total: 4, series: [{ name: "value", latest: 0, total: 4 }] },
            trialConversion: {
              series: [{ name: "Converted to paying", total: 0, latest: 0 }],
            },
            actives: { latest: 6, series: [{ name: "value", latest: 6, total: 6 }] },
            churn: { latest: 2, total: 2, series: [{ name: "Churned subscriptions", latest: 2, total: 2 }] },
          },
        },
      }),
      { asOf: AS_OF, lookbackDays: 14 }
    );
    assert.equal(assembled.finance.gross_mrr, 10);
    assert.equal(assembled.finance.net_mrr, 8.5);
    assert.equal(assembled.finance.arr, 120);
    assert.equal(assembled.field_sources.arr, "derived");
    assert.equal(assembled.finance.period_net_proceeds, 12.5);
    assert.equal(assembled.field_sources.period_net_proceeds, "app_store_connect");
    assert.equal(assembled.finance.refund_count, 1);
    assert.equal(assembled.finance.refund_amount, 3);
    assert.equal(assembled.field_sources.refund_count, "app_store_connect");
    assert.equal(assembled.finance.trial_to_paid_rate, 0);
    assert.equal(assembled.field_sources.trial_to_paid_rate, "derived");
    assert.equal(assembled.finance.download_to_trial_rate, null);
    assert.equal(assembled.finance.logo_churn_rate, 2 / 8);
    assert.equal(assembled.field_sources.logo_churn_rate, "derived");
    assert.equal(assembled.finance.arppu, 5);
    assert.equal(assembled.field_sources.arppu, "derived");
    assert.equal(assembled.finance.estimated_ltv, 5 / (2 / 8));
    assert.equal(assembled.field_sources.estimated_ltv, "derived");
    assert.equal(assembled.finance.lifetime_units_sold, null);
  });

  it("does not turn a real MRR of zero into null", () => {
    const assembled = assembleFinance(
      baseSignals({
        revenueCat: { overview: { byId: { mrr: 0, active_trials: 0 } } },
      }),
      { asOf: AS_OF, lookbackDays: 7 }
    );
    assert.equal(assembled.finance.gross_mrr, 0);
    assert.equal(assembled.finance.net_mrr, 0);
    assert.equal(assembled.finance.arr, 0);
    assert.equal(assembled.finance.active_trials, 0);
    assert.equal(assembled.field_sources.gross_mrr, "revenuecat");
  });
});
