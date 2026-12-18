import assert from "node:assert/strict";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, it, mock } from "node:test";

import { FINANCE_KEYS } from "./catalog.mjs";
import { collectReport, datesInWindow, engagementWindow, isNoSalesReport, windowFor } from "./collect.mjs";
import { assertRevenueCatUrl } from "./http.mjs";
import { parseArgs, resolveDryRun, main } from "./run.mjs";
import { renderMarkdown } from "./format.mjs";

afterEach(() => {
  mock.restoreAll();
});

function pem() {
  const { publicKey, privateKey } = crypto.generateKeyPairSync("ec", { namedCurve: "prime256v1" });
  return { publicKey, pem: String(privateKey.export({ type: "pkcs8", format: "pem" })) };
}

function jsonResponse(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

function textResponse(text, status = 200) {
  return new Response(text, { status, headers: { "Content-Type": "text/plain" } });
}

function decodeJwtPart(part) {
  return JSON.parse(Buffer.from(part, "base64url").toString("utf8"));
}

function ascEnv(privateKey) {
  return {
    APP_STORE_CONNECT_ISSUER_ID: "issuer-1",
    APP_STORE_CONNECT_KEY_ID: "KEY123",
    APP_STORE_CONNECT_PRIVATE_KEY: privateKey,
    APP_STORE_CONNECT_APP_ID: "123",
  };
}

function installFetch(handler) {
  mock.method(globalThis, "fetch", async (url, init) => handler(String(url), init));
}

describe("resolveDryRun and parseArgs", () => {
  it("accepts the CLI flag and the workflow env value", () => {
    assert.equal(resolveDryRun(true, "0"), true);
    assert.equal(resolveDryRun(false, "1"), true);
    assert.equal(resolveDryRun(false, "0"), false);
    assert.equal(resolveDryRun(false, ""), false);
    assert.throws(() => resolveDryRun(false, "maybe"), /KPI_DRY_RUN/);
    assert.equal(parseArgs(["--dry-run", "--lookback-days", "14"]).lookbackDays, "14");
    assert.throws(() => parseArgs(["--nope"]), /Unknown argument/);
  });
});

describe("collectReport live App Store Connect", () => {
  it("verifies the ASC JWT, keeps going when analytics is forbidden, and nulls RevenueCat", async () => {
    const keys = pem();
    const seen = [];
    installFetch(async (url, init) => {
      seen.push(url);
      if (url.includes("itunes.apple.com")) {
        assert.equal(init.headers?.Authorization, undefined);
        return jsonResponse({
          resultCount: 1,
          results: [{
            averageUserRating: 4.5,
            userRatingCount: 12,
            averageUserRatingForCurrentVersion: 5,
            userRatingCountForCurrentVersion: 2,
          }],
        });
      }
      assert.equal(init.headers.Authorization?.startsWith("Bearer "), true);
      const token = init.headers.Authorization.slice("Bearer ".length);
      const [headerPart, payloadPart, signaturePart] = token.split(".");
      assert.equal(decodeJwtPart(headerPart).kid, "KEY123");
      assert.equal(decodeJwtPart(payloadPart).iss, "issuer-1");
      assert.equal(decodeJwtPart(payloadPart).aud, "appstoreconnect-v1");
      assert.equal(
        crypto.verify(
          "sha256",
          Buffer.from(`${headerPart}.${payloadPart}`),
          { key: keys.publicKey, dsaEncoding: "ieee-p1363" },
          Buffer.from(signaturePart, "base64url")
        ),
        true
      );
      if (url.includes("analyticsReportRequests")) {
        return jsonResponse({ errors: [{ code: "FORBIDDEN_ERROR", detail: "analytics not allowed" }] }, 403);
      }
      if (url.includes("appStoreVersions")) {
        return jsonResponse({
          data: [{
            id: "ver-1",
            attributes: { versionString: "1.0.2", appStoreState: "READY_FOR_SALE", platform: "IOS" },
          }],
        });
      }
      if (url.includes("customerReviewSummarizations")) {
        return jsonResponse({
          data: [{ id: "sum-1", attributes: { text: "People like the logger.", territory: "USA" } }],
        });
      }
      if (url.includes("customerReviews")) {
        return jsonResponse({
          data: [{
            id: "rev-1",
            attributes: {
              rating: 2,
              title: "Sync",
              body: "History did not refresh.",
              reviewerNickname: "Ada",
              createdDate: "2026-12-17T00:00:00Z",
              territory: "USA",
            },
          }],
        });
      }
      if (url.includes("api.revenuecat.com")) {
        throw new Error("RevenueCat was called without secrets");
      }
      return jsonResponse({
        data: { id: "123", type: "apps", attributes: { name: "Workout Log AI", bundleId: "com.acianfrocco.FitLog" } },
      });
    });

    const report = await collectReport({
      env: ascEnv(keys.pem),
      now: new Date("2026-12-18T15:00:00.000Z"),
      lookbackDays: 7,
    });

    assert.equal(report.mode, "live");
    assert.equal(report.app_store_connect.live_version.version, "1.0.2");
    assert.equal(report.app_store_connect.live_version.state, "READY_FOR_SALE");
    assert.equal(report.app_store_connect.ratings.storefront_average, 4.5);
    assert.equal(report.app_store_connect.ratings.storefront_count, 12);
    assert.equal(report.app_store_connect.ratings.recent_review_count, 1);
    assert.equal(report.app_store_connect.ratings.recent_review_average, 2);
    assert.equal(report.app_store_connect.apple_review_summaries[0].text, "People like the logger.");
    assert.equal(report.revenuecat.status, "missing_secrets");
    assert.deepEqual(report.revenuecat.missing_secrets, ["REVENUECAT_API_KEY", "REVENUECAT_PROJECT_ID"]);
    assert.match(report.revenuecat.notice, /REVENUECAT_API_KEY/);
    assert.match(report.revenuecat.notice, /sk_/);
    assert.equal(report.finance.gross_mrr, null);
    assert.equal(report.finance.first_time_downloads, null);
    assert.equal(report.finance.paid_acquisition_spend, 0);
    assert.deepEqual(Object.keys(report.finance), FINANCE_KEYS);
    assert.deepEqual(report.missing_sources, report.finance.missing_sources);
    const sourceIds = report.missing_sources.map((source) => source.id);
    assert.ok(sourceIds.includes("REVENUECAT_API_KEY"));
    assert.ok(sourceIds.includes("REVENUECAT_PROJECT_ID"));
    assert.ok(sourceIds.includes("app_store_connect_analytics"));
    assert.ok(sourceIds.includes("APP_STORE_CONNECT_VENDOR_NUMBER"));
    assert.equal(
      report.missing_sources.find((source) => source.id === "app_store_connect_analytics").kind,
      "permission"
    );
    assert.equal(seen.some((url) => url.includes("api.revenuecat.com")), false);
    const markdown = renderMarkdown(report);
    assert.match(markdown, /REVENUECAT_PROJECT_ID/);
    assert.match(markdown, /\| gross_mrr \| null \|/);
  });

  it("fails the run when the App Store Connect app request is unauthorized", async () => {
    const keys = pem();
    installFetch(async () =>
      jsonResponse({ errors: [{ code: "NOT_AUTHORIZED", detail: "bad key" }] }, 401)
    );
    await assert.rejects(
      () => collectReport({ env: ascEnv(keys.pem), now: new Date("2026-12-18T00:00:00.000Z") }),
      /401/
    );
  });

  it("fails before any request when App Store Connect secrets are missing", async () => {
    installFetch(async () => {
      throw new Error("fetch should not run");
    });
    await assert.rejects(
      () => collectReport({ env: {}, now: new Date("2026-12-18T00:00:00.000Z") }),
      /APP_STORE_CONNECT_ISSUER_ID/
    );
  });
});

describe("collectReport RevenueCat and dry run", () => {
  it("does not call RevenueCat when the key is the public appl_ SDK key", async () => {
    const keys = pem();
    installFetch(async (url) => {
      if (url.includes("api.revenuecat.com")) throw new Error("public key was sent to RevenueCat");
      if (url.includes("itunes.apple.com")) return jsonResponse({ resultCount: 0, results: [] });
      if (url.includes("analyticsReportRequests")) {
        return jsonResponse({ errors: [{ code: "FORBIDDEN_ERROR", detail: "no analytics" }] }, 403);
      }
      if (url.includes("appStoreVersions") || url.includes("customerReview")) {
        return jsonResponse({ data: [] });
      }
      return jsonResponse({ data: { id: "123", attributes: { name: "Workout Log AI", bundleId: "com.acianfrocco.FitLog" } } });
    });
    const report = await collectReport({
      env: {
        ...ascEnv(keys.pem),
        REVENUECAT_API_KEY: "appl_public_sdk_key",
        REVENUECAT_PROJECT_ID: "proj_123",
      },
      now: new Date("2026-12-18T00:00:00.000Z"),
    });
    assert.equal(report.revenuecat.status, "misconfigured");
    assert.equal(report.finance.trials_started, null);
    assert.match(report.revenuecat.notice, /appl_/);
    assert.match(report.revenuecat.notice, /sk_/);
  });

  it("keeps an explicit RevenueCat zero and still nulls missing first-time downloads", async () => {
    const keys = pem();
    installFetch(async (url) => {
      if (url.includes("itunes.apple.com")) return jsonResponse({ resultCount: 0, results: [] });
      if (url.includes("analyticsReportRequests")) {
        return jsonResponse({ errors: [{ code: "FORBIDDEN_ERROR", detail: "no analytics" }] }, 403);
      }
      if (url.includes("appStoreVersions") || url.includes("customerReview")) return jsonResponse({ data: [] });
      if (url.includes("api.revenuecat.com")) {
        if (url.includes("/metrics/overview")) {
          return jsonResponse({
            currency: "USD",
            metrics: [
              { id: "mrr", name: "MRR", value: 0, period: "P0D" },
              { id: "active_trials", name: "Active Trials", value: 0, period: "P0D" },
            ],
          });
        }
        if (url.includes("/metrics/revenue")) return jsonResponse({ value: 0, currency: "USD" });
        if (url.includes("/options")) return jsonResponse({ segments: [] });
        return jsonResponse({ values: [[1_700_000_000_000, 0]] });
      }
      return jsonResponse({ data: { id: "123", attributes: { name: "Workout Log AI", bundleId: "com.acianfrocco.FitLog" } } });
    });
    const report = await collectReport({
      env: {
        ...ascEnv(keys.pem),
        REVENUECAT_API_KEY: "sk_test_secret_value",
        REVENUECAT_PROJECT_ID: "proj_123",
      },
      now: new Date("2026-12-18T00:00:00.000Z"),
      lookbackDays: 7,
    });
    assert.equal(report.finance.gross_mrr, 0);
    assert.equal(report.finance.net_mrr, 0);
    assert.equal(report.finance.trials_started, 0);
    assert.equal(report.finance.active_trials, 0);
    assert.equal(report.finance.period_gross_revenue, 0);
    assert.equal(report.finance.first_time_downloads, null);
    assert.equal(report.finance.active_subscribers_by_plan.workoutlogai_premium_monthly, null);
    assert.equal(report.revenuecat.status, "partial");
    assert.equal(report.missing_sources.some((source) => source.fields?.includes("gross_mrr")), false);
  });

  it("does not call the network in --dry-run and still names missing secrets", async () => {
    installFetch(async () => {
      throw new Error("dry run called the network");
    });
    const report = await collectReport({
      env: { KPI_LOOKBACK_DAYS: "7" },
      dryRun: true,
      now: new Date("2026-12-18T00:00:00.000Z"),
    });
    assert.equal(report.mode, "dry-run");
    assert.equal(report.revenuecat.status, "missing_secrets");
    assert.equal(report.finance.gross_mrr, null);
    assert.equal(report.finance.paid_acquisition_spend, 0);
    const ids = report.missing_sources.map((source) => source.id);
    assert.ok(ids.includes("dry_run"));
    assert.ok(ids.includes("REVENUECAT_API_KEY"));
    assert.ok(ids.includes("REVENUECAT_PROJECT_ID"));
    assert.ok(ids.includes("APP_STORE_CONNECT_VENDOR_NUMBER"));
  });
});

describe("run.mjs", () => {
  it("writes a dry-run JSON and Markdown report", async () => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), "fitlog-kpi-"));
    const code = await main(["--dry-run", "--out-dir", dir, "--lookback-days", "7"], {});
    assert.equal(code, 0);
    const json = JSON.parse(fs.readFileSync(path.join(dir, "kpi-report.json"), "utf8"));
    const markdown = fs.readFileSync(path.join(dir, "kpi-report.md"), "utf8");
    assert.equal(json.mode, "dry-run");
    assert.equal(json.finance.paid_acquisition_spend, 0);
    assert.equal(json.finance.gross_mrr, null);
    assert.match(markdown, /REVENUECAT_API_KEY/);
  });
});

describe("assertRevenueCatUrl", () => {
  it("refuses to send the RevenueCat key to another host", () => {
    assert.throws(() => assertRevenueCatUrl("https://example.com/v2/projects"), /example.com/);
  });
});

describe("isNoSalesReport", () => {
  it("accepts Apple's no-sales 404 and rejects an unpublished report", () => {
    assert.equal(isNoSalesReport({ status: 404, message: "There were no sales for the date specified." }), true);
    assert.equal(isNoSalesReport({ status: 404, message: "Report is not available." }), false);
    assert.equal(isNoSalesReport({ status: 500, message: "There were no sales for the date specified." }), false);
  });
});

describe("windowFor", () => {
  it("ends on the last settled Pacific date, not yesterday", () => {
    const early = windowFor(new Date("2026-12-18T12:00:00.000Z"), 7);
    assert.equal(early.end, "2026-12-16");
    assert.equal(early.start, "2026-12-10");
    assert.equal(datesInWindow(early).length, 7);
    const afterPublish = windowFor(new Date("2026-12-18T20:00:00.000Z"), 7);
    assert.equal(afterPublish.end, "2026-12-16");
    const engagement = engagementWindow(early);
    assert.equal(engagement.end, "2026-12-15");
    assert.equal(engagement.start, "2026-12-09");
    assert.equal(datesInWindow(engagement).length, 7);
  });
});

describe("sales report window", () => {
  it("does not treat a missing sales day as a finished period", async () => {
    const keys = pem();
    const header = "SKU\tProduct Type Identifier\tUnits\tDeveloper Proceeds\tParent Identifier\tCurrency of Proceeds";
    const row = "workoutlogai_premium_lifetime\tIA1\t3\t33.33\tworkoutlogai_premium_lifetime\tUSD";
    installFetch(async (url) => {
      if (url.includes("itunes.apple.com")) return jsonResponse({ resultCount: 0, results: [] });
      if (url.includes("analyticsReportRequests")) {
        return jsonResponse({ errors: [{ code: "FORBIDDEN_ERROR", detail: "no analytics" }] }, 403);
      }
      if (url.includes("salesReports")) {
        if (url.includes("2026-12-16")) return textResponse(`${header}\n${row}\n`);
        return jsonResponse({ errors: [{ code: "NOT_FOUND", detail: "Report is not available." }] }, 404);
      }
      if (url.includes("appStoreVersions") || url.includes("customerReview")) return jsonResponse({ data: [] });
      return jsonResponse({ data: { id: "123", attributes: { name: "Workout Log AI", bundleId: "com.acianfrocco.FitLog" } } });
    });
    const report = await collectReport({
      env: { ...ascEnv(keys.pem), APP_STORE_CONNECT_VENDOR_NUMBER: "87654321" },
      now: new Date("2026-12-18T12:00:00.000Z"),
      lookbackDays: 2,
    });
    assert.equal(report.app_store_connect.sales.status, "partial");
    assert.equal(report.finance.lifetime_units_sold, null);
    assert.equal(report.finance.period_net_proceeds, null);
    assert.ok(report.missing_sources.some((source) => source.id === "app_store_connect_sales"));
  });

  it("uses Units times per-unit USD proceeds when every day in the window is present", async () => {
    const keys = pem();
    const header = "SKU\tProduct Type Identifier\tUnits\tDeveloper Proceeds\tParent Identifier\tCurrency of Proceeds";
    const row = "workoutlogai_premium_lifetime\tIA1\t3\t33.33\tworkoutlogai_premium_lifetime\tUSD";
    installFetch(async (url) => {
      if (url.includes("itunes.apple.com")) return jsonResponse({ resultCount: 0, results: [] });
      if (url.includes("analyticsReportRequests")) {
        return jsonResponse({ errors: [{ code: "FORBIDDEN_ERROR", detail: "no analytics" }] }, 403);
      }
      if (url.includes("salesReports")) {
        if (url.includes("2026-12-16")) return textResponse(`${header}\n${row}\n`);
        if (url.includes("2026-12-15")) {
          return jsonResponse({
            errors: [{ code: "NOT_FOUND", detail: "There were no sales for the date specified." }],
          }, 404);
        }
        return textResponse(`${header}\n`);
      }
      if (url.includes("appStoreVersions") || url.includes("customerReview")) return jsonResponse({ data: [] });
      return jsonResponse({ data: { id: "123", attributes: { name: "Workout Log AI", bundleId: "com.acianfrocco.FitLog" } } });
    });
    const report = await collectReport({
      env: { ...ascEnv(keys.pem), APP_STORE_CONNECT_VENDOR_NUMBER: "87654321" },
      now: new Date("2026-12-18T12:00:00.000Z"),
      lookbackDays: 2,
    });
    assert.equal(report.app_store_connect.sales.days, 2);
    assert.equal(report.finance.lifetime_units_sold.period, 3);
    assert.equal(report.finance.lifetime_units_sold.cumulative, null);
    assert.equal(report.finance.period_net_proceeds, 99.99);
    assert.equal(report.field_sources.period_net_proceeds, "app_store_connect");
  });
});
