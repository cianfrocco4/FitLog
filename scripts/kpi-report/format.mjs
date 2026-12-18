/**
 * Markdown KPI summary for the weekly brief and $GITHUB_STEP_SUMMARY.
 * Null is printed as `null` so it cannot be read as zero.
 */

import { PLAN_PRODUCTS } from "./catalog.mjs";

function cell(value) {
  if (value == null) return "null";
  if (typeof value === "number") {
    if (Number.isInteger(value)) return String(value);
    return String(Math.round(value * 10000) / 10000);
  }
  return escapeMd(value);
}

function escapeMd(value) {
  return String(value ?? "")
    .replace(/\|/g, "\\|")
    .replace(/\r?\n/g, " ")
    .trim();
}

function money(value) {
  if (value == null) return "null";
  return `$${value.toFixed(2)}`;
}

function sourceCell(report, field) {
  return report.field_sources?.[field] || "missing";
}

const REVENUE_ROWS = [
  ["gross_mrr", "money"],
  ["net_mrr", "money"],
  ["arr", "money"],
  ["period_gross_revenue", "money"],
  ["period_net_proceeds", "money"],
  ["refund_count", "number"],
  ["refund_amount", "money"],
  ["lifetime_units_sold", "lifetime"],
];

const TRIAL_ROWS = [
  "first_time_downloads",
  "trials_started",
  "active_trials",
  "trial_to_paid_conversions",
  "trial_to_paid_rate",
  "download_to_trial_rate",
];

const CHURN_ROWS = [
  "active_paid_subscriptions",
  "churned_subscriptions",
  "logo_churn_rate",
  "revenue_churn_rate",
  "m2_paid_retention",
  "m3_paid_retention",
  "m12_annual_renewal_rate",
];

const LTV_ROWS = [
  ["arppu", "money"],
  ["estimated_ltv", "money"],
  ["paid_acquisition_spend", "money"],
];

function metricCell(kind, value) {
  if (kind === "money") return money(value);
  if (kind === "lifetime") {
    if (value == null) return "null";
    return `period ${cell(value.period)}, cumulative ${cell(value.cumulative)}`;
  }
  return cell(value);
}

function metricTable(report, rows) {
  const lines = ["| Field | Value | Source |", "| --- | --- | --- |"];
  for (const row of rows) {
    const [field, kind] = Array.isArray(row) ? row : [row, "number"];
    lines.push(
      `| ${field} | ${metricCell(kind, report.finance[field])} | ${sourceCell(report, field)} |`
    );
  }
  return lines.join("\n");
}

function planTable(report) {
  const lines = [
    "| Product | Price | Active subscribers | New paid | Renewal rate |",
    "| --- | --- | --- | --- | --- |",
  ];
  for (const product of PLAN_PRODUCTS) {
    lines.push(
      `| \`${product.id}\` | ${money(product.priceUsd)} | ${cell(report.finance.active_subscribers_by_plan[product.id])} | ${cell(report.finance.new_paid_by_plan[product.id])} | ${cell(report.finance.renewal_rate_by_plan[product.id])} |`
    );
  }
  return lines.join("\n");
}

function missingTable(sources) {
  if (!sources.length) return "None. Every contracted metric was observed or derived.";
  const lines = ["| Source | Kind | Fields | Why |", "| --- | --- | --- | --- |"];
  for (const source of sources) {
    lines.push(
      `| \`${escapeMd(source.id)}\` | ${escapeMd(source.kind)} | ${escapeMd((source.fields || []).join(", "))} | ${escapeMd(source.detail)} |`
    );
  }
  return lines.join("\n");
}

function reviewLines(reviews) {
  if (!reviews?.length) return "_No customer reviews in this payload._";
  const lines = ["| Date | Stars | Territory | Title |", "| --- | --- | --- | --- |"];
  for (const review of reviews.slice(0, 8)) {
    lines.push(
      `| ${escapeMd(review.createdDate || "")} | ${cell(review.rating)} | ${escapeMd(review.territory || "")} | ${escapeMd(review.title || review.body || "")} |`
    );
  }
  return lines.join("\n");
}

export function renderMarkdown(report) {
  const finance = report.finance;
  const asc = report.app_store_connect;
  const rc = report.revenuecat;
  const live = asc.live_version;
  const sections = [];

  sections.push(`# Workout Log AI KPI report`);
  sections.push("");
  sections.push("`null` is missing data. It is not zero. The only intentional zero is `paid_acquisition_spend`, the no-paid-spend guardrail.");
  sections.push("");
  sections.push("| | |");
  sections.push("| --- | --- |");
  sections.push(`| As of (UTC) | ${finance.as_of_utc} |`);
  sections.push(`| Lookback | ${finance.lookback_days} days (${report.window.start} – ${report.window.end}) |`);
  sections.push(`| Mode | ${report.mode} |`);
  sections.push(`| Schema | finance v${report.schema_version} |`);
  sections.push("");
  sections.push("## Missing sources");
  sections.push("");
  sections.push(missingTable(finance.missing_sources));
  sections.push("");
  sections.push("## Revenue and plan mix");
  sections.push("");
  sections.push(metricTable(report, REVENUE_ROWS));
  sections.push("");
  sections.push(planTable(report));
  sections.push("");
  sections.push("## Trial conversion");
  sections.push("");
  sections.push(metricTable(report, TRIAL_ROWS));
  sections.push("");
  sections.push("## Churn and cohort retention");
  sections.push("");
  sections.push(metricTable(report, CHURN_ROWS));
  sections.push("");
  sections.push("## LTV and acquisition");
  sections.push("");
  sections.push(metricTable(report, LTV_ROWS));
  sections.push("");
  sections.push("## App Store Connect");
  sections.push("");
  sections.push(`- App: ${escapeMd(asc.app?.name || "unknown")} (\`${escapeMd(asc.app?.bundle_id || "")}\`, id \`${escapeMd(asc.app?.id || "")}\`)`);
  sections.push(
    live
      ? `- Live version: ${escapeMd(live.version)} (${escapeMd(live.state)}, ${escapeMd(live.platform || "IOS")})`
      : "- Live version: null (no READY_FOR_SALE version in the versions payload)"
  );
  if (asc.versions?.length) {
    const recent = asc.versions
      .slice(0, 5)
      .map((version) => `${version.version} ${version.state}`)
      .join("; ");
    sections.push(`- Recent versions: ${escapeMd(recent)}`);
  }
  sections.push(
    `- Storefront rating: ${cell(asc.ratings?.storefront_average)} across ${cell(asc.ratings?.storefront_count)} ratings (iTunes lookup, current version ${cell(asc.ratings?.current_version_average)} / ${cell(asc.ratings?.current_version_count)})`
  );
  sections.push(
    `- Recent written reviews: count ${cell(asc.ratings?.recent_review_count)}, average ${cell(asc.ratings?.recent_review_average)}`
  );
  sections.push("");
  sections.push(reviewLines(asc.reviews));
  sections.push("");
  if (asc.apple_review_summaries?.length) {
    sections.push("### Apple review summary");
    sections.push("");
    for (const summary of asc.apple_review_summaries.slice(0, 3)) {
      sections.push(`- ${escapeMd(summary.territory || summary.locale || "IOS")}: ${escapeMd(summary.text || "")}`);
    }
    sections.push("");
  }
  sections.push("### Sales and analytics");
  sections.push("");
  sections.push(`- Sales report: ${asc.sales?.status || "skipped"}`);
  sections.push(`- Sales app units (not first-time downloads): ${cell(asc.sales?.app_units)}`);
  sections.push(`- Sales update units: ${cell(asc.sales?.update_units)}`);
  sections.push(`- Sales developer proceeds: ${money(asc.sales?.proceeds)}`);
  sections.push(`- Analytics: ${asc.analytics?.status || "skipped"}`);
  sections.push(`- Impressions: ${cell(asc.analytics?.impressions)}`);
  sections.push(`- Product page views: ${cell(asc.analytics?.product_page_views)}`);
  if (asc.analytics?.engagement_window) {
    const engagement = asc.analytics.engagement_window;
    sections.push(`- Engagement window: ${engagement.start} – ${engagement.end} (one day earlier than downloads; Discovery and Engagement needs three days to finish)`);
  }
  sections.push(`- First-time downloads: ${cell(asc.analytics?.first_time_downloads)}`);
  sections.push(`- Crashes (opt-in): ${cell(asc.analytics?.crashes)}`);
  sections.push(`- Sessions (opt-in): ${cell(asc.analytics?.sessions)}`);
  sections.push(`- Crashes per 1,000 sessions: ${cell(asc.analytics?.crashes_per_1000_sessions)} (not a crash-free-user rate)`);
  sections.push("");
  sections.push("## RevenueCat");
  sections.push("");
  sections.push(`- Status: \`${rc.status}\``);
  if (rc.missing_secrets?.length) {
    sections.push(`- Missing secrets: ${rc.missing_secrets.map((name) => `\`${name}\``).join(", ")}`);
  }
  if (rc.notice) {
    sections.push("");
    sections.push(rc.notice);
  }
  if (rc.overview?.length) {
    sections.push("");
    sections.push("| Overview metric | Value | Period |");
    sections.push("| --- | --- | --- |");
    for (const metric of rc.overview) {
      sections.push(`| ${escapeMd(metric.name || metric.id)} | ${cell(metric.value)} | ${escapeMd(metric.period || "")} |`);
    }
  }
  sections.push("");
  sections.push("Field notes live in `kpi-report.json` under `field_notes`. The source column above is `field_sources`.");
  sections.push("");
  return `${sections.join("\n")}\n`;
}
