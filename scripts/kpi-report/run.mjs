#!/usr/bin/env node
/**
 * Weekly Workout Log AI KPI report.
 *
 *   node scripts/kpi-report/run.mjs
 *   node scripts/kpi-report/run.mjs --dry-run
 *   node scripts/kpi-report/run.mjs --lookback-days 14 --out-dir kpi-reports
 *
 * Credentials come from the environment. Never pass a .p8 or API key as an argument.
 * See docs/KPI_REPORT.md.
 */

import fs from "node:fs";
import path from "node:path";
import { pathToFileURL } from "node:url";

import { collectReport } from "./collect.mjs";
import { renderMarkdown } from "./format.mjs";

export function parseArgs(argv) {
  const args = { dryRun: false, lookbackDays: null, outDir: null, help: false };
  for (let index = 0; index < argv.length; index += 1) {
    const arg = argv[index];
    if (arg === "--dry-run") args.dryRun = true;
    else if (arg === "--help" || arg === "-h") args.help = true;
    else if (arg === "--lookback-days") {
      args.lookbackDays = argv[index + 1];
      index += 1;
    } else if (arg === "--out-dir") {
      args.outDir = argv[index + 1];
      index += 1;
    } else {
      throw new Error(`Unknown argument: ${arg}`);
    }
  }
  if ((argv.includes("--lookback-days") && args.lookbackDays == null) || (argv.includes("--out-dir") && !args.outDir)) {
    throw new Error("--lookback-days and --out-dir require a value.");
  }
  return args;
}

export function resolveDryRun(flag, envValue) {
  if (flag) return true;
  if (envValue == null || String(envValue).trim() === "") return false;
  const text = String(envValue).trim().toLowerCase();
  if (text === "1" || text === "true" || text === "yes") return true;
  if (text === "0" || text === "false" || text === "no") return false;
  throw new Error(`KPI_DRY_RUN must be 1 or 0 (got ${JSON.stringify(String(envValue))}).`);
}

function helpText() {
  return `Usage: node scripts/kpi-report/run.mjs [--dry-run] [--lookback-days N] [--out-dir DIR]

Writes kpi-report.json and kpi-report.md. --dry-run makes no network calls.
Live mode reads APP_STORE_CONNECT_* from the environment. RevenueCat is optional.
`;
}

export async function main(argv = process.argv.slice(2), env = process.env) {
  const args = parseArgs(argv);
  if (args.help) {
    console.log(helpText());
    return 0;
  }
  const dryRun = resolveDryRun(args.dryRun, env.KPI_DRY_RUN);
  const report = await collectReport({
    env,
    dryRun,
    lookbackDays: args.lookbackDays ?? env.KPI_LOOKBACK_DAYS,
  });
  const markdown = renderMarkdown(report);
  const outDir = path.resolve(args.outDir || env.KPI_OUT_DIR || "kpi-reports");
  fs.mkdirSync(outDir, { recursive: true });
  fs.writeFileSync(path.join(outDir, "kpi-report.json"), `${JSON.stringify(report, null, 2)}\n`);
  fs.writeFileSync(path.join(outDir, "kpi-report.md"), markdown);
  console.log(
    JSON.stringify({
      mode: report.mode,
      outDir,
      revenueCat: report.revenuecat.status,
      missingSources: report.missing_sources.map((source) => source.id),
      appStoreConnect: report.app_store_connect.status,
    })
  );
  return 0;
}

const isMain = process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href;

if (isMain) {
  main().catch((err) => {
    console.error(err?.stack || String(err));
    process.exit(1);
  });
}
