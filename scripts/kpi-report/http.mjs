/**
 * HTTP helpers for the KPI report. The App Store Connect bearer token is
 * sent only to api.appstoreconnect.apple.com. Segment files use their
 * signed URL with no Authorization header.
 */

import { AscApiError, ascRequest, formatAscError, resolveAscUrl } from "../asc/client.mjs";
import { gunzipIfNeeded } from "./parse.mjs";

const RC_HOST = "api.revenuecat.com";

export class RcApiError extends Error {
  constructor(message, { status, url, body }) {
    super(message);
    this.name = "RcApiError";
    this.status = status;
    this.url = url;
    this.body = body;
  }
}

export function redact(text, secrets) {
  let out = String(text ?? "");
  for (const secret of secrets) {
    if (secret && String(secret).length > 6) {
      out = out.split(String(secret)).join("[redacted]");
    }
  }
  return out;
}

export async function readHttpText(res) {
  const buffer = Buffer.from(await res.arrayBuffer());
  return gunzipIfNeeded(buffer);
}

export async function ascSend(token, urlOrPath, { method = "GET", body } = {}) {
  return ascRequest(token, urlOrPath, method === "GET" && body === undefined ? undefined : { method, body });
}

export async function ascGetText(token, urlOrPath) {
  const url = resolveAscUrl(urlOrPath);
  const res = await fetch(url, {
    method: "GET",
    headers: {
      Authorization: `Bearer ${token}`,
      Accept: "application/a-gzip, application/json, text/plain",
    },
    signal: AbortSignal.timeout(30000),
  });
  const text = await readHttpText(res);
  if (!res.ok) {
    let parsed;
    try {
      parsed = text ? JSON.parse(text) : {};
    } catch {
      parsed = { raw: text.slice(0, 500) };
    }
    const detail = formatAscError(parsed, text);
    throw new AscApiError(`ASC ${res.status} GET ${new URL(url).pathname}: ${detail}`, {
      status: res.status,
      method: "GET",
      url,
      body: parsed,
    });
  }
  return text;
}

export function assertRevenueCatUrl(urlOrPath) {
  const url = urlOrPath.startsWith("https://")
    ? new URL(urlOrPath)
    : new URL(urlOrPath, "https://api.revenuecat.com");
  if (url.hostname !== RC_HOST) {
    throw new Error(`Refusing to send the RevenueCat key to ${url.hostname}`);
  }
  return url.toString();
}

export async function rcGet(apiKey, urlOrPath) {
  const url = assertRevenueCatUrl(urlOrPath);
  const res = await fetch(url, {
    method: "GET",
    headers: {
      Authorization: `Bearer ${apiKey}`,
      Accept: "application/json",
    },
    signal: AbortSignal.timeout(30000),
  });
  const text = await res.text();
  let parsed;
  try {
    parsed = text ? JSON.parse(text) : {};
  } catch {
    parsed = { raw: text.slice(0, 300) };
  }
  if (!res.ok) {
    const detail =
      parsed?.message ||
      parsed?.error ||
      (Array.isArray(parsed?.errors)
        ? parsed.errors.map((error) => error.message || error.detail || error.type).filter(Boolean).join("; ")
        : "") ||
      text.slice(0, 300) ||
      "empty error body";
    throw new RcApiError(`RevenueCat ${res.status} GET ${new URL(url).pathname}: ${redact(detail, [apiKey])}`, {
      status: res.status,
      url,
      body: parsed,
    });
  }
  return parsed;
}

export async function downloadSignedReport(url) {
  const parsed = new URL(url);
  if (parsed.protocol !== "https:") {
    throw new Error(`Refusing non-HTTPS analytics download (${parsed.protocol})`);
  }
  const res = await fetch(parsed.toString(), {
    method: "GET",
    headers: { Accept: "application/a-gzip, text/csv, text/plain, */*" },
    redirect: "follow",
    signal: AbortSignal.timeout(30000),
  });
  const text = await readHttpText(res);
  if (!res.ok) {
    throw new Error(`Analytics download ${res.status} from ${parsed.hostname}`);
  }
  if (text.length > 8_000_000) {
    throw new Error(`Analytics download from ${parsed.hostname} exceeded 8MB`);
  }
  return text;
}
