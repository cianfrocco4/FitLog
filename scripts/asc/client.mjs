/**
 * Minimal App Store Connect HTTP client (global fetch, no npm dependencies).
 */

export const ASC_BASE = "https://api.appstoreconnect.apple.com";
const ASC_HOST = "api.appstoreconnect.apple.com";

export function formatAscError(body, rawText) {
  if (body && Array.isArray(body.errors) && body.errors.length > 0) {
    return body.errors
      .map((error) => {
        const code = error.code ? `${error.code}: ` : "";
        const detail = error.detail || error.title || "";
        return `${code}${detail}`.trim();
      })
      .join("; ");
  }
  if (body && typeof body === "object" && body.raw) {
    return String(body.raw).slice(0, 500);
  }
  if (rawText) return String(rawText).slice(0, 500);
  return "empty error body";
}

export function resolveAscUrl(urlOrPath) {
  if (urlOrPath.startsWith("https://") || urlOrPath.startsWith("http://")) {
    const url = new URL(urlOrPath);
    if (url.hostname !== ASC_HOST) {
      throw new Error(
        `Refusing to send the App Store Connect token to ${url.hostname}`
      );
    }
    return url.toString();
  }
  if (!urlOrPath.startsWith("/")) {
    throw new Error(`ASC path must start with / (got ${urlOrPath})`);
  }
  return `${ASC_BASE}${urlOrPath}`;
}

function pathForLog(url) {
  const parsed = new URL(url);
  const path = `${parsed.pathname}${parsed.search}`;
  return path.length > 300 ? `${path.slice(0, 300)}…` : path;
}

export class AscApiError extends Error {
  constructor(message, { status, method, url, body }) {
    super(message);
    this.name = "AscApiError";
    this.status = status;
    this.method = method;
    this.url = url;
    this.body = body;
  }
}

export async function ascRequest(token, urlOrPath, options = {}) {
  const method = options.method || "GET";
  const url = resolveAscUrl(urlOrPath);
  const headers = {
    Authorization: `Bearer ${token}`,
    Accept: "application/json",
  };
  let body;
  if (options.body !== undefined) {
    headers["Content-Type"] = "application/json";
    body = JSON.stringify(options.body);
  }
  const res = await fetch(url, { method, headers, body });
  if (res.status === 204) {
    return null;
  }
  const text = await res.text();
  let parsed;
  try {
    parsed = text ? JSON.parse(text) : {};
  } catch {
    parsed = { raw: text };
  }
  if (!res.ok) {
    const detail = formatAscError(parsed, text);
    throw new AscApiError(
      `ASC ${res.status} ${method} ${pathForLog(url)}: ${detail}`,
      { status: res.status, method, url, body: parsed }
    );
  }
  return parsed;
}

/** Follow links.next, refusing any host other than App Store Connect. */
export async function ascGetAll(token, urlOrPath, { maxPages = 5 } = {}) {
  const data = [];
  const included = [];
  let next = urlOrPath;
  let pages = 0;
  while (next && pages < maxPages) {
    const body = await ascRequest(token, next);
    pages += 1;
    if (Array.isArray(body?.data)) data.push(...body.data);
    if (Array.isArray(body?.included)) included.push(...body.included);
    next = body?.links?.next || null;
  }
  return { data, included, truncated: Boolean(next) };
}
