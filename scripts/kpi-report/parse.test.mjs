import assert from "node:assert/strict";
import zlib from "node:zlib";
import { describe, it } from "node:test";

import {
  chooseAnalyticsReports,
  combineAnalyticsInstances,
  findProductSegmentId,
  gunzipIfNeeded,
  parseChartBody,
  parseDelimited,
  parseOverviewMetrics,
  summarizeAnalyticsCsv,
  summarizeSalesTsv,
} from "./parse.mjs";

describe("summarizeAnalyticsCsv", () => {
  it("sums first-time downloads, impressions, and product page views", () => {
    const csv = [
      "Date,Event,Page Type,Download Type,Counts,Unique Counts",
      "2026-12-01,Impression,, ,10,8",
      "2026-12-01,Page view,Product page,,4,3",
      "2026-12-01,Page view,In-App Event,,9,9",
      "2026-12-01,, ,First-time download,6,6",
      "2026-12-01,, ,Redownload,2,2",
    ].join("\n");
    const summary = summarizeAnalyticsCsv(csv);
    assert.equal(summary.impressions, 10);
    assert.equal(summary.productPageViews, 4);
    assert.equal(summary.firstTimeDownloads, 6);
    assert.equal(summary.crashes, null);
  });

  it("treats a downloads file with no first-time rows as zero, and leaves impressions null", () => {
    const csv = "Download Type,Counts\nRedownload,3\n";
    const summary = summarizeAnalyticsCsv(csv);
    assert.equal(summary.firstTimeDownloads, 0);
    assert.equal(summary.impressions, null);
  });

  it("sums crashes and sessions when those columns exist", () => {
    const csv = "App Version,Crashes,Unique Devices,Sessions\n1.0.2,2,2,40\n";
    const summary = summarizeAnalyticsCsv(csv);
    assert.equal(summary.crashes, 2);
    assert.equal(summary.sessions, 40);
    assert.equal(summary.uniqueDevices, 2);
    assert.equal(summary.firstTimeDownloads, null);
  });
});

describe("summarizeSalesTsv", () => {
  it("multiplies per-unit proceeds by units and treats a positive refund price as a refund", () => {
    const tsv = [
      "SKU\tProduct Type Identifier\tUnits\tDeveloper Proceeds\tParent Identifier\tCurrency of Proceeds",
      "workoutlogai\t1\t5\t0.00\t\tUSD",
      "workoutlogai\t7\t2\t0.00\t\tUSD",
      "workoutlogai\t1\t-1\t0.70\t\tUSD",
      "other_iap\tIA1\t4\t0.85\tother_iap\tUSD",
    ].join("\n");
    const summary = summarizeSalesTsv(tsv);
    assert.equal(summary.appUnits, 4);
    assert.equal(summary.updateUnits, 2);
    assert.equal(summary.refundUnits, 1);
    assert.equal(summary.refundProceeds, 0.7);
    assert.equal(summary.proceeds, 2.7);
    assert.equal(summary.moneyReady, true);
    assert.equal(summary.sawLifetimeSku, false);
    assert.equal(summary.lifetimeUnits, null);
  });

  it("does not add proceeds across currencies", () => {
    const tsv = [
      "Units\tDeveloper Proceeds\tCurrency of Proceeds",
      "2\t1.00\tUSD",
      "1\t1.00\tEUR",
    ].join("\n");
    const summary = summarizeSalesTsv(tsv);
    assert.equal(summary.moneyReady, false);
    assert.equal(summary.proceeds, null);
    assert.equal(summary.refundProceeds, null);
  });

  it("keeps an explicit zero lifetime row as zero", () => {
    const tsv = [
      "SKU\tProduct Type Identifier\tUnits\tDeveloper Proceeds",
      "workoutlogai_premium_lifetime\tIA1\t0\t0.00",
    ].join("\n");
    const summary = summarizeSalesTsv(tsv);
    assert.equal(summary.sawLifetimeSku, true);
    assert.equal(summary.lifetimeUnits, 0);
  });
});

describe("combineAnalyticsInstances", () => {
  it("keeps the later restatement of an event date and drops dates outside the window", () => {
    const early = summarizeAnalyticsCsv(
      [
        "Date,Download Type,Counts",
        "2026-12-16,First-time download,4",
        "2026-12-10,First-time download,9",
      ].join("\n")
    );
    const later = summarizeAnalyticsCsv(
      ["Date,Download Type,Counts", "2026-12-16,First-time download,6"].join("\n")
    );
    const combined = combineAnalyticsInstances(
      [
        { processingDate: "2026-12-17", complete: true, summaries: [early] },
        { processingDate: "2026-12-18", complete: true, summaries: [later] },
      ],
      { start: "2026-12-11", end: "2026-12-16" }
    );
    assert.equal(combined.complete, true);
    assert.equal(combined.firstTimeDownloads, 6);
  });

  it("omits Discovery and Engagement dates until three days after the event", () => {
    const summary = summarizeAnalyticsCsv(
      ["Date,Event,Counts", "2026-12-16,Impression,10"].join("\n")
    );
    const tooSoon = combineAnalyticsInstances(
      [{ processingDate: "2026-12-18", complete: true, summaries: [summary] }],
      { start: "2026-12-16", end: "2026-12-16" },
      { finalizedLagDays: 3 }
    );
    assert.equal(tooSoon.complete, false);
    assert.equal(tooSoon.impressions, null);
    const ready = combineAnalyticsInstances(
      [{ processingDate: "2026-12-19", complete: true, summaries: [summary] }],
      { start: "2026-12-16", end: "2026-12-16" },
      { finalizedLagDays: 3 }
    );
    assert.equal(ready.complete, true);
    assert.equal(ready.impressions, 10);
  });

  it("does not publish a shorter sum when a later lookback day is still unfinalized", () => {
    const summary = summarizeAnalyticsCsv(
      [
        "Date,Event,Counts,Unique Devices",
        "2026-12-15,Impression,4,1",
        "2026-12-16,Impression,9,7",
      ].join("\n")
    );
    const combined = combineAnalyticsInstances(
      [{ processingDate: "2026-12-18", complete: true, summaries: [summary] }],
      { start: "2026-12-15", end: "2026-12-16" },
      { finalizedLagDays: 3 }
    );
    assert.equal(combined.complete, false);
    assert.equal(combined.impressions, null);
    assert.equal(combined.uniqueDevices, null);
  });

  it("treats the window as incomplete until an instance two days after the event date is processed", () => {
    const partial = summarizeAnalyticsCsv(
      ["Date,Download Type,Counts", "2026-12-17,First-time download,4"].join("\n")
    );
    const combined = combineAnalyticsInstances(
      [{ processingDate: "2026-12-18", complete: true, summaries: [partial] }],
      { start: "2026-12-11", end: "2026-12-17" }
    );
    assert.equal(combined.complete, false);
    assert.equal(combined.firstTimeDownloads, null);
  });

  it("returns null measures when an instance failed to download", () => {
    const summary = summarizeAnalyticsCsv("Date,Download Type,Counts\n2026-12-16,First-time download,4\n");
    const combined = combineAnalyticsInstances(
      [{ processingDate: "2026-12-17", complete: false, summaries: [summary] }],
      { start: "2026-12-16", end: "2026-12-16" }
    );
    assert.equal(combined.complete, false);
    assert.equal(combined.firstTimeDownloads, null);
  });
});

describe("chooseAnalyticsReports", () => {
  it("prefers the Standard report over Detailed", () => {
    const picked = chooseAnalyticsReports([
      { id: "d1", attributes: { name: "App Store Downloads Detailed" } },
      { id: "s1", attributes: { name: "App Store Downloads Standard" } },
    ]);
    assert.equal(picked.downloads.id, "s1");
    assert.equal(picked.downloads.variant, "standard");
  });
});

describe("parseDelimited", () => {
  it("unescapes quotes", () => {
    const parsed = parseDelimited('Title,Body\n"Hello, world","She said ""hi"""\n');
    assert.equal(parsed.rows[0].Title, "Hello, world");
    assert.equal(parsed.rows[0].Body, 'She said "hi"');
  });
});

describe("parseChartBody", () => {
  it("reads a timestamped matrix and maps product segments", () => {
    const parsed = parseChartBody({
      values: [[1_700_000_000_000, 10, 0, 2]],
      segments: [
        { id: "workoutlogai_premium_monthly", display_name: "Monthly" },
        { id: "workoutlogai_premium_annual", display_name: "Annual" },
        { id: "workoutlogai_premium_lifetime", display_name: "Lifetime" },
      ],
    });
    assert.equal(parsed.segmented, true);
    assert.equal(parsed.byProduct.workoutlogai_premium_monthly.latest, 10);
    assert.equal(parsed.byProduct.workoutlogai_premium_annual.latest, 0);
    assert.equal(parsed.byProduct.workoutlogai_premium_lifetime.total, 2);
    assert.equal(parsed.latest, null);
  });

  it("parses cohort retention rates from period labels", () => {
    const parsed = parseChartBody({
      periods: [
        { display_name: "Cohort size", unit: "#" },
        { display_name: "Month 0", unit: "#" },
        { display_name: "Month 1", unit: "#" },
        { display_name: "Month 2", unit: "#" },
        { display_name: "Month 3", unit: "#" },
        { display_name: "Month 12", unit: "#" },
      ],
      values: [
        { cohort: "2026-01", period: 0, value: 100, segment: "workoutlogai_premium_annual" },
        { cohort: "2026-01", period: 2, value: 80, segment: "workoutlogai_premium_annual" },
        { cohort: "2026-01", period: 5, value: 40, segment: "workoutlogai_premium_annual" },
        { cohort: "2026-01", period: 0, value: 50 },
        { cohort: "2026-01", period: 3, value: 35 },
        { cohort: "2026-01", period: 4, value: 30 },
      ],
    });
    const annual = parsed.retention.cohorts.find((cohort) => cohort.segment === "workoutlogai_premium_annual");
    const overall = parsed.retention.cohorts.find((cohort) => cohort.segment == null);
    assert.equal(annual.rates["Month 1"], 0.8);
    assert.equal(annual.rates["Month 12"], 0.4);
    assert.equal(overall.rates["Month 2"], 0.7);
    assert.equal(overall.rates["Month 3"], 0.6);
  });
});

describe("parseOverviewMetrics", () => {
  it("indexes metrics by id and keeps a real zero", () => {
    const parsed = parseOverviewMetrics({
      currency: "USD",
      metrics: [
        { id: "mrr", name: "MRR", value: 0, period: "P0D" },
        { id: "active_trials", name: "Active Trials", value: 4, period: "P0D" },
      ],
    });
    assert.equal(parsed.byId.mrr, 0);
    assert.equal(parsed.byId.active_trials, 4);
  });
});

describe("findProductSegmentId", () => {
  it("returns a segment whose id mentions product", () => {
    assert.equal(
      findProductSegmentId({
        segments: [
          { id: "country", display_name: "Country" },
          { id: "product_identifier", display_name: "Product" },
        ],
      }),
      "product_identifier"
    );
  });
});

describe("gunzipIfNeeded", () => {
  it("inflates gzip and passes plain text through", () => {
    const plain = "SKU\tUnits\nworkoutlogai\t1\n";
    const gzip = zlib.gzipSync(Buffer.from(plain));
    assert.equal(gunzipIfNeeded(gzip), plain);
    assert.equal(gunzipIfNeeded(Buffer.from(plain)), plain);
  });
});
