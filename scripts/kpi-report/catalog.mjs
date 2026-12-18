/**
 * Workout Log AI product ids. These match Configuration.storekit
 * and RevenueCatConfig.swift. Do not rename them here only.
 */

export const PLAN_PRODUCTS = [
  {
    id: "workoutlogai_premium_monthly",
    name: "Premium Monthly",
    priceUsd: 5.99,
    period: "month",
  },
  {
    id: "workoutlogai_premium_annual",
    name: "Premium Annual",
    priceUsd: 49.99,
    period: "year",
  },
  {
    id: "workoutlogai_premium_lifetime",
    name: "Premium Lifetime",
    priceUsd: 99.99,
    period: "lifetime",
  },
];

export const PLAN_IDS = PLAN_PRODUCTS.map((product) => product.id);

/** Apple Small Business Program commission. net_mrr keeps the other 85%. */
export const APPLE_SMALL_BUSINESS_FEE_RATE = 0.15;
export const APPLE_SMALL_BUSINESS_KEEP_RATE = 1 - APPLE_SMALL_BUSINESS_FEE_RATE;

export const ASC_SECRETS = [
  "APP_STORE_CONNECT_ISSUER_ID",
  "APP_STORE_CONNECT_KEY_ID",
  "APP_STORE_CONNECT_PRIVATE_KEY",
  "APP_STORE_CONNECT_APP_ID",
];

export const REVENUECAT_SECRETS = ["REVENUECAT_API_KEY", "REVENUECAT_PROJECT_ID"];

export const OPTIONAL_VENDOR_SECRET = "APP_STORE_CONNECT_VENDOR_NUMBER";

/** Finance object keys, in the order WL - Finance asked for. */
export const FINANCE_KEYS = [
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
  "first_time_downloads",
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
  "paid_acquisition_spend",
  "as_of_utc",
  "lookback_days",
  "missing_sources",
];

export function emptyPlanMap() {
  return {
    workoutlogai_premium_monthly: null,
    workoutlogai_premium_annual: null,
    workoutlogai_premium_lifetime: null,
  };
}

export function matchProductId(name) {
  const text = String(name ?? "");
  if (!text) return null;
  for (const id of PLAN_IDS) {
    if (text === id || text.includes(id)) return id;
  }
  return null;
}
