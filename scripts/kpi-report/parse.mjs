/**
 * Pure parsers for App Store Connect reports and RevenueCat chart payloads.
 * Missing cells stay null. A real zero is returned only when the file or
 * payload actually contained a zero.
 */

import zlib from "node:zlib";

import { emptyPlanMap, matchProductId } from "./catalog.mjs";

export function parseNumber(raw) {
  if (typeof raw === "number") return Number.isFinite(raw) ? raw : null;
  if (raw == null) return null;
  const text = String(raw).trim();
  if (!text || text === "—" || text.toLowerCase() === "null") return null;
  const normalized = text.replace(/[$,]/g, "");
  if (!/^[+-]?\d+(\.\d+)?$/.test(normalized)) return null;
  const value = Number(normalized);
  return Number.isFinite(value) ? value : null;
}

function splitDelimitedLine(line, delimiter) {
  const out = [];
  let current = "";
  let inQuotes = false;
  for (let i = 0; i < line.length; i += 1) {
    const ch = line[i];
    if (inQuotes) {
      if (ch === '"') {
        if (line[i + 1] === '"') {
          current += '"';
          i += 1;
        } else {
          inQuotes = false;
        }
      } else {
        current += ch;
      }
    } else if (ch === '"') {
      inQuotes = true;
    } else if (ch === delimiter) {
      out.push(current);
      current = "";
    } else {
      current += ch;
    }
  }
  out.push(current);
  return out;
}

export function parseDelimited(text) {
  const cleaned = String(text ?? "").replace(/^\uFEFF/, "").trim();
  if (!cleaned) return { headers: [], rows: [] };
  const rawLines = cleaned.split(/\r?\n/).filter((line) => line.trim().length > 0);
  const headerLine = rawLines[0];
  const tabs = (headerLine.match(/\t/g) || []).length;
  const commas = (headerLine.match(/,/g) || []).length;
  const delimiter = tabs > commas ? "\t" : ",";
  const parsed = rawLines.map((line) => splitDelimitedLine(line, delimiter));
  const headers = parsed[0].map((header) => header.trim());
  const rows = parsed.slice(1).map((cols) => {
    const row = {};
    headers.forEach((header, index) => {
      row[header] = cols[index] ?? "";
    });
    return row;
  });
  return { headers, rows, delimiter };
}

function headerName(headers, ...names) {
  const wanted = new Set(names.map((name) => name.toLowerCase()));
  return headers.find((header) => wanted.has(header.toLowerCase())) ?? null;
}

function cell(row, headers, ...names) {
  const header = headerName(headers, ...names);
  if (!header) return undefined;
  return row[header];
}

function hasHeader(headers, ...names) {
  return headerName(headers, ...names) != null;
}

const ANALYTICS_METRIC_KEYS = [
  "impressions",
  "productPageViews",
  "firstTimeDownloads",
  "crashes",
  "sessions",
  "uniqueDevices",
];

function emptyAnalyticsMetrics() {
  return {
    impressions: null,
    productPageViews: null,
    firstTimeDownloads: null,
    crashes: null,
    sessions: null,
    uniqueDevices: null,
  };
}

function addMetric(bucket, key, amount) {
  if (amount == null || !bucket) return;
  bucket[key] = (bucket[key] ?? 0) + amount;
}

function eventDate(value) {
  const text = String(value ?? "").trim().slice(0, 10);
  return /^\d{4}-\d{2}-\d{2}$/.test(text) ? text : null;
}

/**
 * One analytics report file. Totals stay null when the column is absent.
 * When a Date column exists, byDate holds the same measures per event date.
 * A file with no Date column cannot be placed in the lookback window.
 */
export function summarizeAnalyticsCsv(text) {
  const { headers, rows } = parseDelimited(text);
  const dated = hasHeader(headers, "Date");
  const result = {
    rowCount: rows.length,
    headers,
    dated,
    byDate: dated ? {} : null,
    ...emptyAnalyticsMetrics(),
  };
  if (!headers.length) return result;

  const hasCounts = hasHeader(headers, "Counts");
  const hasEvent = hasHeader(headers, "Event");
  const hasPageType = hasHeader(headers, "Page Type");
  const hasDownloadType = hasHeader(headers, "Download Type");
  const hasCrashes = hasHeader(headers, "Crashes");
  const hasDevices = hasHeader(headers, "Unique Devices");
  const hasSessions = hasHeader(headers, "Sessions", "Session Count");

  const bucketFor = (date) => {
    if (!dated || !date) return null;
    if (!result.byDate[date]) result.byDate[date] = emptyAnalyticsMetrics();
    return result.byDate[date];
  };

  for (const row of rows) {
    const date = dated ? eventDate(cell(row, headers, "Date")) : null;
    if (dated && !date) continue;
    const bucket = bucketFor(date);

    if (hasDownloadType && hasCounts) {
      if (result.firstTimeDownloads == null) result.firstTimeDownloads = 0;
      if (bucket && bucket.firstTimeDownloads == null) bucket.firstTimeDownloads = 0;
      const type = String(cell(row, headers, "Download Type") ?? "");
      if (/first[\s-]*time/i.test(type)) {
        const count = parseNumber(cell(row, headers, "Counts"));
        addMetric(result, "firstTimeDownloads", count);
        addMetric(bucket, "firstTimeDownloads", count);
      }
    }

    if (hasEvent && hasCounts) {
      const event = String(cell(row, headers, "Event") ?? "").trim().toLowerCase();
      const count = parseNumber(cell(row, headers, "Counts"));
      if (event === "impression" || event === "page view" || event === "pageview") {
        if (result.impressions == null) result.impressions = 0;
        if (result.productPageViews == null) result.productPageViews = 0;
        if (bucket) {
          if (bucket.impressions == null) bucket.impressions = 0;
          if (bucket.productPageViews == null) bucket.productPageViews = 0;
        }
      }
      if (count != null && event === "impression") {
        addMetric(result, "impressions", count);
        addMetric(bucket, "impressions", count);
      }
      const productPage =
        !hasPageType || /product/i.test(String(cell(row, headers, "Page Type") ?? ""));
      if (count != null && (event === "page view" || event === "pageview") && productPage) {
        addMetric(result, "productPageViews", count);
        addMetric(bucket, "productPageViews", count);
      }
    }

    if (hasCrashes) {
      if (result.crashes == null) result.crashes = 0;
      if (bucket && bucket.crashes == null) bucket.crashes = 0;
      addMetric(result, "crashes", parseNumber(cell(row, headers, "Crashes")));
      addMetric(bucket, "crashes", parseNumber(cell(row, headers, "Crashes")));
    }

    if (hasDevices) {
      if (result.uniqueDevices == null) result.uniqueDevices = 0;
      if (bucket && bucket.uniqueDevices == null) bucket.uniqueDevices = 0;
      addMetric(result, "uniqueDevices", parseNumber(cell(row, headers, "Unique Devices")));
      addMetric(bucket, "uniqueDevices", parseNumber(cell(row, headers, "Unique Devices")));
    }

    if (hasSessions) {
      if (result.sessions == null) result.sessions = 0;
      if (bucket && bucket.sessions == null) bucket.sessions = 0;
      addMetric(result, "sessions", parseNumber(cell(row, headers, "Sessions", "Session Count")));
      addMetric(bucket, "sessions", parseNumber(cell(row, headers, "Sessions", "Session Count")));
    }
  }

  return result;
}

function addIsoDays(iso, days) {
  const date = new Date(`${iso}T00:00:00.000Z`);
  date.setUTCDate(date.getUTCDate() + days);
  return date.toISOString().slice(0, 10);
}

/**
 * Segments of one instance are partitions and are summed.
 * A later instance that restates the same event date replaces the earlier one.
 * Rows outside the lookback window are dropped. An event date is included only
 * after `finalizedLagDays` (downloads are final after 2 days, Discovery and
 * Engagement after 3). If any in-window date is still being restated, the
 * totals stay null instead of publishing the shorter sum as the full window.
 * Undated or incomplete instances do the same.
 */
export function combineAnalyticsInstances(instances, window, { finalizedLagDays = 2 } = {}) {
  const totals = emptyAnalyticsMetrics();
  const byDate = new Map();
  let complete = true;

  for (const instance of instances) {
    if (!instance.complete) complete = false;
    const processingDate = String(instance.processingDate ?? "").slice(0, 10);
    const summed = {};
    for (const summary of instance.summaries || []) {
      if (!summary?.dated || !summary.byDate) {
        complete = false;
        continue;
      }
      for (const [date, metrics] of Object.entries(summary.byDate)) {
        if (!summed[date]) summed[date] = emptyAnalyticsMetrics();
        for (const key of ANALYTICS_METRIC_KEYS) addMetric(summed[date], key, metrics[key]);
      }
    }
    for (const [date, metrics] of Object.entries(summed)) {
      const previous = byDate.get(date);
      if (!previous || processingDate >= previous.processingDate) {
        byDate.set(date, { processingDate, metrics });
      }
    }
  }

  if (!complete) return { complete: false, dates: 0, finalizedThrough: null, ...totals };

  let dates = 0;
  let finalizedThrough = null;
  let omittedUnfinalized = false;
  let onlyDevices = null;
  for (const [date, entry] of byDate) {
    if (date < window.start || date > window.end) continue;
    const readyOn = addIsoDays(date, finalizedLagDays);
    if (!entry.processingDate || entry.processingDate < readyOn) {
      omittedUnfinalized = true;
      continue;
    }
    dates += 1;
    onlyDevices = dates === 1 ? entry.metrics.uniqueDevices : null;
    if (!finalizedThrough || date > finalizedThrough) finalizedThrough = date;
    for (const key of ANALYTICS_METRIC_KEYS) {
      if (key === "uniqueDevices") continue;
      addMetric(totals, key, entry.metrics[key]);
    }
  }
  if (omittedUnfinalized || (dates === 0 && instances.length > 0)) {
    return { complete: false, dates: 0, finalizedThrough: null, ...emptyAnalyticsMetrics() };
  }
  if (dates === 1) totals.uniqueDevices = onlyDevices ?? null;
  return { complete: true, dates, finalizedThrough, ...totals };
}

export function reportKind(name) {
  const text = String(name || "").toLowerCase();
  if (text.includes("discovery") && text.includes("engagement")) return "engagement";
  if (text.includes("download")) return "downloads";
  if (text.includes("crash")) return "crashes";
  if (text.includes("session")) return "sessions";
  return null;
}

function reportVariant(name) {
  const text = String(name || "").toLowerCase();
  if (text.includes("detailed")) return "detailed";
  if (text.includes("standard")) return "standard";
  return "unspecified";
}

/** Prefer the Standard analytics report over Detailed when both exist. */
export function chooseAnalyticsReports(reports) {
  const rank = { standard: 0, unspecified: 1, detailed: 2 };
  const picked = new Map();
  for (const report of reports) {
    const name = report?.name || report?.attributes?.name || "";
    const kind = reportKind(name);
    if (!kind) continue;
    const variant = reportVariant(name);
    const current = picked.get(kind);
    if (!current || rank[variant] < rank[current.variant]) {
      picked.set(kind, { id: report.id, name, variant, kind });
    }
  }
  return Object.fromEntries(picked);
}

const APP_UNIT_TYPES = new Set(["1", "1F", "1T", "1E"]);
const UPDATE_UNIT_TYPES = new Set(["7", "7F", "7T", "7E"]);
const LIFETIME_SKU = "workoutlogai_premium_lifetime";

/**
 * One daily Sales SUMMARY TSV.
 * Apple's Developer Proceeds column is the per-unit amount. The row total is
 * Units × Developer Proceeds. Refund rows keep a positive per-unit proceeds
 * and a negative Units value.
 * lifetimeUnits stays null when the lifetime SKU never appears.
 * proceeds stays null unless every money row is explicitly USD.
 */
export function summarizeSalesTsv(text) {
  const { headers, rows } = parseDelimited(text);
  const hasCurrency = hasHeader(headers, "Currency of Proceeds");
  const summary = {
    rowCount: rows.length,
    headers,
    appUnits: 0,
    updateUnits: 0,
    proceeds: 0,
    refundUnits: 0,
    refundProceeds: 0,
    lifetimeUnits: null,
    sawLifetimeSku: false,
    hasSkuColumn: hasHeader(headers, "SKU", "Parent Identifier"),
    moneyReady: true,
  };
  if (!headers.length) {
    summary.moneyReady = false;
    summary.proceeds = null;
    summary.refundProceeds = null;
    return summary;
  }

  for (const row of rows) {
    const units = parseNumber(cell(row, headers, "Units"));
    const perUnit = parseNumber(cell(row, headers, "Developer Proceeds"));
    const extended = units != null && perUnit != null ? units * perUnit : null;
    const type = String(cell(row, headers, "Product Type Identifier") ?? "").trim();
    const sku = String(cell(row, headers, "SKU") ?? "").trim();
    const parent = String(cell(row, headers, "Parent Identifier") ?? "").trim();
    if (units != null && APP_UNIT_TYPES.has(type)) summary.appUnits += units;
    if (units != null && UPDATE_UNIT_TYPES.has(type)) summary.updateUnits += units;
    if (extended != null) {
      const currency = hasCurrency
        ? String(cell(row, headers, "Currency of Proceeds") ?? "").trim().toUpperCase()
        : "";
      if (currency !== "USD") summary.moneyReady = false;
      summary.proceeds += extended;
      if (extended < 0) summary.refundProceeds += Math.abs(extended);
    }
    if (units != null && units < 0) summary.refundUnits += Math.abs(units);
    if (sku === LIFETIME_SKU || parent === LIFETIME_SKU) {
      summary.sawLifetimeSku = true;
      summary.lifetimeUnits = (summary.lifetimeUnits ?? 0) + (units ?? 0);
    }
  }
  if (!summary.moneyReady) {
    summary.proceeds = null;
    summary.refundProceeds = null;
  }
  return summary;
}

export function mergeSalesSummaries(parts) {
  if (!parts.length) return null;
  const merged = {
    days: parts.length,
    appUnits: 0,
    updateUnits: 0,
    proceeds: 0,
    refundUnits: 0,
    refundProceeds: 0,
    lifetimeUnits: null,
    sawLifetimeSku: false,
    moneyReady: parts.every((part) => part.moneyReady),
  };
  for (const part of parts) {
    merged.appUnits += part.appUnits;
    merged.updateUnits += part.updateUnits;
    merged.refundUnits += part.refundUnits;
    if (part.proceeds != null) merged.proceeds += part.proceeds;
    if (part.refundProceeds != null) merged.refundProceeds += part.refundProceeds;
    if (part.sawLifetimeSku) {
      merged.sawLifetimeSku = true;
      merged.lifetimeUnits = (merged.lifetimeUnits ?? 0) + (part.lifetimeUnits ?? 0);
    }
  }
  if (!merged.moneyReady) {
    merged.proceeds = null;
    merged.refundProceeds = null;
  }
  return merged;
}

function isTimestamp(value) {
  return (
    typeof value === "number" &&
    (value > 1e12 || (value > 1e9 && value < 1e11))
  );
}

function segmentLabel(segment) {
  if (typeof segment === "string") return { name: segment, isTotal: false, unit: null };
  const name = String(segment?.id || segment?.display_name || segment?.name || "value");
  return {
    name,
    isTotal: Boolean(segment?.is_total || segment?.isTotal) || /^total$/i.test(name),
    unit: segment?.unit ?? null,
  };
}

function labelsForWidth(body, width) {
  const segments = Array.isArray(body?.segments) ? body.segments : [];
  const measures = Array.isArray(body?.measures) ? body.measures : [];
  const source = segments.length === width ? segments : measures.length === width ? measures : null;
  if (!source) {
    return Array.from({ length: width }, (_, index) => ({
      name: width === 1 ? "value" : `series_${index + 1}`,
      isTotal: false,
      unit: null,
    }));
  }
  return source.map(segmentLabel);
}

function finalizePoints(points) {
  const nums = points.filter((value) => value != null);
  if (!nums.length) return { latest: null, total: null };
  return {
    latest: nums[nums.length - 1],
    total: nums.reduce((sum, value) => sum + value, 0),
  };
}

function chartLevel(series, key) {
  if (!series.length) return null;
  const totalSeries = series.find((item) => item.isTotal);
  if (totalSeries && totalSeries[key] != null) return totalSeries[key];
  if (series.length === 1) return series[0][key];
  return null;
}

function parseMatrix(values, body) {
  const sample = values.find((row) => row.length > 0) || [];
  const leadingTimestamp = sample.length > 1 && isTimestamp(sample[0]);
  const width = leadingTimestamp ? sample.length - 1 : sample.length;
  const labels = labelsForWidth(body, width);
  const buckets = labels.map((label) => ({ ...label, points: [] }));
  for (const row of values) {
    const nums = leadingTimestamp ? row.slice(1) : row.slice();
    nums.forEach((value, index) => {
      if (!buckets[index]) return;
      buckets[index].points.push(parseNumber(value));
    });
  }
  const series = buckets.map((bucket) => {
    const stats = finalizePoints(bucket.points);
    return {
      name: bucket.name,
      isTotal: bucket.isTotal,
      latest: stats.latest,
      total: stats.total,
    };
  });
  const productSeries = series.filter((item) => matchProductId(item.name));
  const segmented = productSeries.length > 0;
  const byProduct = segmented ? emptyPlanMap() : null;
  if (segmented) {
    for (const item of productSeries) {
      byProduct[matchProductId(item.name)] = { latest: item.latest, total: item.total };
    }
  }
  return {
    kind: "matrix",
    latest: chartLevel(series, "latest"),
    total: chartLevel(series, "total"),
    series,
    byProduct,
    segmented,
    retention: null,
  };
}

function toRate(value, size, unit) {
  if (value == null) return null;
  const label = String(unit || "").toLowerCase();
  if (label.includes("%") || label.includes("percent") || label === "ratio") {
    return value > 1 ? value / 100 : value;
  }
  if (label.includes("#") || label.includes("count") || label.includes("subscription")) {
    if (size == null || size <= 0) return null;
    return value / size;
  }
  if (value > 1) {
    if (size == null || size <= 0 || value > size) return null;
    return value / size;
  }
  return value;
}

function retentionFromCohorts(cohorts) {
  return {
    kind: "cohort",
    latest: null,
    total: null,
    series: [],
    byProduct: null,
    segmented: cohorts.some((cohort) => cohort.segment),
    retention: { cohorts },
  };
}

function buildCohortRates(label, segment, numbers, periods) {
  const periodMeta = Array.isArray(periods) ? periods : [];
  let size = null;
  numbers.forEach((value, index) => {
    const name = String(periodMeta[index]?.display_name || periodMeta[index]?.name || "");
    if (index === 0 || /cohort size|^size$/i.test(name)) {
      if (size == null && value != null) size = value;
    }
  });
  const rates = {};
  numbers.forEach((value, index) => {
    const meta = periodMeta[index] || {};
    const name = String(meta.display_name || meta.name || "");
    if (!/month|^m\s*\d+$/i.test(name.trim())) return;
    const rate = toRate(value, size, meta.unit);
    if (rate != null) rates[name.trim()] = rate;
  });
  return { label, segment, size, rates };
}

function parseCohortObjects(values, periods) {
  const groups = new Map();
  for (const row of values) {
    const label = String(row.cohort ?? row.cohort_date ?? "");
    const period = row.period;
    const value = parseNumber(row.value);
    if (!label || typeof period !== "number" || value == null) continue;
    const segmentRaw = row.segment ?? row.product_id ?? row.product ?? null;
    const segment = segmentRaw == null || segmentRaw === "" ? null : String(segmentRaw);
    const key = `${segment ?? ""}||${label}`;
    if (!groups.has(key)) groups.set(key, { label, segment, numbers: [] });
    const group = groups.get(key);
    group.numbers[period] = value;
  }
  const cohorts = [...groups.values()].map((group) =>
    buildCohortRates(group.label, group.segment, group.numbers, periods)
  );
  return retentionFromCohorts(cohorts);
}

function parseCohortArrays(values, periods) {
  const cohorts = values.map((row) => {
    const label = String(row[0]);
    const numbers = row.slice(1).map((value) => parseNumber(value));
    return buildCohortRates(label, null, numbers, periods);
  });
  return retentionFromCohorts(cohorts);
}

export function parseChartBody(body) {
  const empty = {
    kind: "empty",
    latest: null,
    total: null,
    series: [],
    byProduct: null,
    segmented: false,
    retention: null,
  };
  if (!body || typeof body !== "object") return empty;
  const values = body.values;
  if (!Array.isArray(values) || values.length === 0) return empty;
  if (values.every((row) => row && typeof row === "object" && !Array.isArray(row))) {
    return parseCohortObjects(values, body.periods);
  }
  if (values.every((row) => Array.isArray(row))) {
    if (values.every((row) => typeof row[0] === "string")) {
      return parseCohortArrays(values, body.periods);
    }
    return parseMatrix(values, body);
  }
  return { ...empty, kind: "unknown" };
}

export function parseOverviewMetrics(body) {
  const metrics = Array.isArray(body?.metrics) ? body.metrics : [];
  const byId = {};
  const list = [];
  for (const metric of metrics) {
    const id = String(metric?.id ?? "").trim();
    const value = parseNumber(metric?.value);
    if (!id || value == null) continue;
    byId[id.toLowerCase()] = value;
    list.push({
      id,
      name: metric.name || id,
      value,
      period: metric.period || null,
      unit: metric.unit || null,
    });
  }
  return {
    currency: body?.currency || null,
    byId,
    list,
  };
}

export function findProductSegmentId(options) {
  const segments = Array.isArray(options?.segments) ? options.segments : [];
  for (const segment of segments) {
    const id = String(segment?.id ?? "");
    const name = String(segment?.display_name ?? segment?.name ?? "");
    if (/product/i.test(id) || /product/i.test(name)) return id || name || null;
  }
  return null;
}

export function gunzipIfNeeded(buffer) {
  const buf = Buffer.isBuffer(buffer) ? buffer : Buffer.from(buffer);
  if (buf.length >= 2 && buf[0] === 0x1f && buf[1] === 0x8b) {
    return zlib.gunzipSync(buf).toString("utf8");
  }
  return buf.toString("utf8");
}

export function overviewValue(byId, ...ids) {
  if (!byId) return null;
  for (const id of ids) {
    const value = byId[id.toLowerCase()];
    if (value != null) return value;
  }
  return null;
}
