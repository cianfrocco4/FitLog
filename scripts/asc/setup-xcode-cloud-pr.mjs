#!/usr/bin/env node
/**
 * Idempotently create or update the Xcode Cloud "PR Tests" workflow.
 *
 * Reuses JWT signing and the ASC HTTP client from scripts/asc/.
 *
 *   node scripts/asc/setup-xcode-cloud-pr.mjs --dry-run
 *   DRY_RUN=false node scripts/asc/setup-xcode-cloud-pr.mjs
 *
 * Required env: APP_STORE_CONNECT_ISSUER_ID, APP_STORE_CONNECT_KEY_ID,
 * APP_STORE_CONNECT_PRIVATE_KEY, APP_STORE_CONNECT_APP_ID.
 * Optional env: DRY_RUN (default true), ASC_WORKFLOW_NAME (default "PR Tests").
 *
 * Never prints secrets, JWTs, or private keys.
 */

import { resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

import { ascRequest, AscApiError } from "./client.mjs";
import { makeAscToken } from "./jwt.mjs";

export const DEFAULT_WORKFLOW_NAME = "PR Tests";
export const TESTFLIGHT_WORKFLOW_NAME = "TestFlight";
export const PR_TEST_PLAN_NAME = "FitLogPR";
export const CONTAINER_FILE_PATH = "FitLog.xcodeproj";
export const PREFERRED_IPHONE_NAMES = [
  "iPhone 17 Pro",
  "iPhone 17",
  "iPhone 16 Pro",
  "iPhone 16",
  "iPhone 15 Pro",
  "iPhone 15",
];

export const IOS_PATH_MATCHERS = [
  { directory: "FitLog" },
  { directory: "FitLogTests" },
  { directory: "FitLogUITests" },
  { directory: "FitLogWidgets" },
  { directory: "FitLogLiveActivityExtension" },
  { directory: "Shared" },
  { directory: "FitLog.xcodeproj" },
  { fileName: "FitLogPR.xctestplan" },
  { directory: "Config" },
  { fileName: "Configuration.storekit" },
];

const WORKFLOW_DESCRIPTION =
  "Runs FitLogPR unit tests on pull requests targeting main.";

/** Default true so a local run without DRY_RUN cannot mutate App Store Connect. */
export function parseDryRun(value, { defaultValue = true } = {}) {
  if (value == null || String(value).trim() === "") return defaultValue;
  const text = String(value).trim().toLowerCase();
  if (text === "1" || text === "true" || text === "yes") return true;
  if (text === "0" || text === "false" || text === "no") return false;
  throw new Error(`DRY_RUN must be true or false (got ${JSON.stringify(String(value))}).`);
}

function blankToNull(value) {
  const text = String(value ?? "").trim();
  return text ? text : null;
}

export function readOptions(env = {}, argv = []) {
  const args = Array.isArray(argv) ? argv : [];
  let workflowName = blankToNull(env.ASC_WORKFLOW_NAME) || DEFAULT_WORKFLOW_NAME;
  let dryRun = parseDryRun(env.DRY_RUN ?? env.ASC_DRY_RUN, { defaultValue: true });

  for (let i = 0; i < args.length; i += 1) {
    const arg = args[i];
    if (arg === "--dry-run") {
      dryRun = true;
      continue;
    }
    if (arg === "--no-dry-run") {
      dryRun = false;
      continue;
    }
    if (arg === "--workflow-name") {
      const next = blankToNull(args[i + 1]);
      if (!next) throw new Error("--workflow-name requires a value.");
      workflowName = next;
      i += 1;
      continue;
    }
    if (arg.startsWith("--workflow-name=")) {
      const next = blankToNull(arg.slice("--workflow-name=".length));
      if (!next) throw new Error("--workflow-name requires a value.");
      workflowName = next;
    }
  }

  return { dryRun, workflowName };
}

export function buildPullRequestStartCondition() {
  return {
    source: { isAllMatch: true },
    destination: {
      isAllMatch: false,
      patterns: [{ pattern: "main", isPrefix: false }],
    },
    filesAndFoldersRule: {
      mode: "START_IF_ANY_FILE_MATCHES",
      matchers: IOS_PATH_MATCHERS.map((matcher) => ({ ...matcher })),
    },
    autoCancel: true,
  };
}

export function buildTestAction({ testDestination }) {
  if (!testDestination || testDestination.kind !== "SIMULATOR") {
    throw new Error("TEST action requires a single SIMULATOR test destination.");
  }
  return {
    name: "Test - iOS",
    actionType: "TEST",
    platform: "IOS",
    scheme: "FitLog",
    isRequiredToPass: true,
    testConfiguration: {
      kind: "SPECIFIC_TEST_PLANS",
      testPlanName: PR_TEST_PLAN_NAME,
      testDestinations: [
        {
          kind: "SIMULATOR",
          deviceTypeName: testDestination.deviceTypeName,
          deviceTypeIdentifier: testDestination.deviceTypeIdentifier,
          runtimeName: testDestination.runtimeName,
          runtimeIdentifier: testDestination.runtimeIdentifier,
        },
      ],
    },
  };
}

function workflowAttributes({ workflowName, testDestination }) {
  return {
    name: workflowName,
    description: WORKFLOW_DESCRIPTION,
    isEnabled: true,
    isLockedForEditing: false,
    clean: false,
    containerFilePath: CONTAINER_FILE_PATH,
    pullRequestStartCondition: buildPullRequestStartCondition(),
    actions: [buildTestAction({ testDestination })],
  };
}

function toolchainRelationships({ xcodeVersionId, macOsVersionId }) {
  if (!xcodeVersionId || !macOsVersionId) {
    throw new Error("xcodeVersion and macOsVersion IDs are required.");
  }
  return {
    xcodeVersion: {
      data: { type: "ciXcodeVersions", id: xcodeVersionId },
    },
    macOsVersion: {
      data: { type: "ciMacOsVersions", id: macOsVersionId },
    },
  };
}

export function buildCreatePayload({
  workflowName = DEFAULT_WORKFLOW_NAME,
  productId,
  repositoryId,
  xcodeVersionId,
  macOsVersionId,
  testDestination,
}) {
  if (!productId || !repositoryId) {
    throw new Error("productId and repositoryId are required to create a workflow.");
  }
  return {
    data: {
      type: "ciWorkflows",
      attributes: workflowAttributes({ workflowName, testDestination }),
      relationships: {
        ...toolchainRelationships({ xcodeVersionId, macOsVersionId }),
        product: { data: { type: "ciProducts", id: productId } },
        repository: { data: { type: "scmRepositories", id: repositoryId } },
      },
    },
  };
}

export function buildUpdatePayload({
  workflowId,
  workflowName = DEFAULT_WORKFLOW_NAME,
  xcodeVersionId,
  macOsVersionId,
  testDestination,
}) {
  if (!workflowId) {
    throw new Error("workflowId is required to update a workflow.");
  }
  return {
    data: {
      type: "ciWorkflows",
      id: workflowId,
      attributes: workflowAttributes({ workflowName, testDestination }),
      relationships: toolchainRelationships({ xcodeVersionId, macOsVersionId }),
    },
  };
}

export function findWorkflowByName(workflows, workflowName) {
  const wanted = String(workflowName || "").trim().toLowerCase();
  if (!wanted) return null;
  const list = Array.isArray(workflows) ? workflows : [];
  return (
    list.find((workflow) => String(workflow?.attributes?.name || "").trim() === workflowName) ||
    list.find(
      (workflow) => String(workflow?.attributes?.name || "").trim().toLowerCase() === wanted
    ) ||
    null
  );
}

function relationshipId(workflow, name) {
  return workflow?.relationships?.[name]?.data?.id || null;
}

function lastModifiedMs(workflow) {
  const raw = workflow?.attributes?.lastModifiedDate;
  const ms = raw ? Date.parse(raw) : NaN;
  return Number.isFinite(ms) ? ms : 0;
}

function hasToolchain(workflow) {
  return Boolean(relationshipId(workflow, "xcodeVersion") && relationshipId(workflow, "macOsVersion"));
}

export function selectToolchainWorkflow(workflows) {
  const list = (Array.isArray(workflows) ? workflows : []).filter(hasToolchain);
  if (list.length === 0) {
    throw new Error("No Xcode Cloud workflow has both xcodeVersion and macOsVersion.");
  }

  const exact = list.find(
    (workflow) => String(workflow?.attributes?.name || "").trim() === TESTFLIGHT_WORKFLOW_NAME
  );
  if (exact) {
    return {
      workflow: exact,
      xcodeVersionId: relationshipId(exact, "xcodeVersion"),
      macOsVersionId: relationshipId(exact, "macOsVersion"),
      matchedBy: "testflight",
    };
  }

  const fuzzy = list
    .filter((workflow) =>
      String(workflow?.attributes?.name || "")
        .toLowerCase()
        .includes("testflight")
    )
    .sort((a, b) => lastModifiedMs(b) - lastModifiedMs(a))[0];
  if (fuzzy) {
    return {
      workflow: fuzzy,
      xcodeVersionId: relationshipId(fuzzy, "xcodeVersion"),
      macOsVersionId: relationshipId(fuzzy, "macOsVersion"),
      matchedBy: "testflight-fuzzy",
    };
  }

  const latest = [...list].sort((a, b) => lastModifiedMs(b) - lastModifiedMs(a))[0];
  return {
    workflow: latest,
    xcodeVersionId: relationshipId(latest, "xcodeVersion"),
    macOsVersionId: relationshipId(latest, "macOsVersion"),
    matchedBy: "latest",
  };
}

function parseRuntimeVersion(runtimeName) {
  const match = String(runtimeName || "").match(/(\d+)(?:\.(\d+))?(?:\.(\d+))?/);
  if (!match) return [0, 0, 0];
  return [Number(match[1] || 0), Number(match[2] || 0), Number(match[3] || 0)];
}

function compareRuntime(a, b) {
  const left = parseRuntimeVersion(a?.runtimeName);
  const right = parseRuntimeVersion(b?.runtimeName);
  for (let i = 0; i < 3; i += 1) {
    if (left[i] !== right[i]) return left[i] - right[i];
  }
  return 0;
}

function latestRuntime(availableRuntimes) {
  const runtimes = (Array.isArray(availableRuntimes) ? availableRuntimes : []).filter(
    (runtime) => runtime && (runtime.runtimeName || runtime.runtimeIdentifier)
  );
  if (runtimes.length === 0) return null;
  return [...runtimes].sort(compareRuntime).at(-1);
}

export function selectIphoneSimulatorDestination(testDestinations) {
  const simulators = (Array.isArray(testDestinations) ? testDestinations : []).filter(
    (destination) =>
      destination?.kind === "SIMULATOR" &&
      String(destination.deviceTypeName || "").startsWith("iPhone")
  );
  if (simulators.length === 0) {
    throw new Error("The selected Xcode version has no iPhone simulator test destinations.");
  }

  let picked = null;
  for (const name of PREFERRED_IPHONE_NAMES) {
    picked = simulators.find((destination) => destination.deviceTypeName === name);
    if (picked) break;
  }
  if (!picked) picked = simulators[0];

  if (picked.runtimeName && picked.runtimeIdentifier) {
    return {
      kind: "SIMULATOR",
      deviceTypeName: picked.deviceTypeName,
      deviceTypeIdentifier: picked.deviceTypeIdentifier,
      runtimeName: picked.runtimeName,
      runtimeIdentifier: picked.runtimeIdentifier,
    };
  }

  const runtime = latestRuntime(picked.availableRuntimes);
  if (!runtime) {
    throw new Error(
      `iPhone simulator ${picked.deviceTypeName} has no available runtime on this Xcode version.`
    );
  }
  return {
    kind: "SIMULATOR",
    deviceTypeName: picked.deviceTypeName,
    deviceTypeIdentifier: picked.deviceTypeIdentifier,
    runtimeName: runtime.runtimeName,
    runtimeIdentifier: runtime.runtimeIdentifier,
  };
}

export function workflowHasArchiveAction(workflow) {
  const actions = workflow?.attributes?.actions;
  if (!Array.isArray(actions)) return false;
  return actions.some((action) => action?.actionType === "ARCHIVE");
}

export function assertSafeToPatchWorkflow(workflow) {
  if (!workflow?.id) return;
  const name = workflow?.attributes?.name || workflow.id;
  const actions = workflow?.attributes?.actions;
  if (!Array.isArray(actions)) {
    throw new Error(
      `Refusing to PATCH workflow ${JSON.stringify(name)} because its actions could not be inspected.`
    );
  }
  if (workflowHasArchiveAction(workflow)) {
    throw new Error(
      `Refusing to PATCH workflow ${JSON.stringify(name)} because it contains an ARCHIVE action. The PR setup script must not overwrite a release or TestFlight workflow.`
    );
  }
}

export function planWorkflowMutation({
  existingWorkflow,
  workflowName = DEFAULT_WORKFLOW_NAME,
  productId,
  repositoryId,
  xcodeVersionId,
  macOsVersionId,
  testDestination,
}) {
  if (existingWorkflow?.id) {
    assertSafeToPatchWorkflow(existingWorkflow);
    return {
      method: "PATCH",
      path: `/v1/ciWorkflows/${encodeURIComponent(existingWorkflow.id)}`,
      body: buildUpdatePayload({
        workflowId: existingWorkflow.id,
        workflowName,
        xcodeVersionId,
        macOsVersionId,
        testDestination,
      }),
    };
  }
  return {
    method: "POST",
    path: "/v1/ciWorkflows",
    body: buildCreatePayload({
      workflowName,
      productId,
      repositoryId,
      xcodeVersionId,
      macOsVersionId,
      testDestination,
    }),
  };
}

function targetByName(plan, name) {
  return (plan?.testTargets || []).find((entry) => entry?.target?.name === name) || null;
}

export function validateFitLogPrTestPlan(plan, fullPlan) {
  const errors = [];
  if (!plan || typeof plan !== "object") {
    return { ok: false, errors: ["FitLogPR.xctestplan is not an object"] };
  }
  const unit = targetByName(plan, "FitLogTests");
  const ui = targetByName(plan, "FitLogUITests");
  if (!unit) errors.push("FitLogPR.xctestplan must include FitLogTests");
  if (ui) errors.push("FitLogPR.xctestplan must run FitLogTests only and must not include FitLogUITests");
  const extraTargets = (plan.testTargets || [])
    .map((entry) => entry?.target?.name)
    .filter((name) => name && name !== "FitLogTests");
  if (extraTargets.length > 0 && !ui) {
    errors.push(
      `FitLogPR.xctestplan must run FitLogTests only (found ${extraTargets.join(", ")})`
    );
  }
  if (fullPlan) {
    const expected = targetByName(fullPlan, "FitLogTests")?.target;
    const actual = unit?.target;
    if (expected && actual) {
      if (actual.identifier !== expected.identifier) {
        errors.push(
          `FitLogTests identifier ${actual.identifier} does not match ${expected.identifier}`
        );
      }
      if (actual.containerPath !== expected.containerPath) {
        errors.push("FitLogTests containerPath does not match FitLog.xctestplan");
      }
    }
  }
  return { ok: errors.length === 0, errors };
}

export function validateFitLogScheme(schemeXml) {
  const errors = [];
  const xml = String(schemeXml || "");
  if (!/reference = "container:FitLog\.xctestplan"\s+default = "YES"/.test(xml)) {
    errors.push("FitLog.xcscheme must keep FitLog.xctestplan as default = YES");
  }
  if (!/reference = "container:FitLogPR\.xctestplan"/.test(xml)) {
    errors.push("FitLog.xcscheme must reference FitLogPR.xctestplan");
  }
  if (/reference = "container:FitLogPR\.xctestplan"\s+default = "YES"/.test(xml)) {
    errors.push("FitLogPR.xctestplan must not become the default test plan");
  }
  return { ok: errors.length === 0, errors };
}

async function getAllPages(request, token, path, { maxPages = 5 } = {}) {
  const data = [];
  const included = [];
  let next = path;
  let pages = 0;
  let lastBody = null;
  while (next && pages < maxPages) {
    const body = await request(token, next);
    lastBody = body;
    pages += 1;
    if (Array.isArray(body?.data)) data.push(...body.data);
    if (Array.isArray(body?.included)) included.push(...body.included);
    next = body?.links?.next || null;
  }
  return { data, included, truncated: Boolean(next), lastBody };
}

function firstRepositoryId(ciProductBody, repositoriesPage) {
  const related = ciProductBody?.data?.relationships?.primaryRepositories?.data;
  if (Array.isArray(related) && related[0]?.id) return related[0].id;
  if (related?.id) return related.id;
  const included = (ciProductBody?.included || []).find((item) => item?.type === "scmRepositories");
  if (included?.id) return included.id;
  const listed = repositoriesPage?.data;
  if (Array.isArray(listed) && listed[0]?.id) return listed[0].id;
  return null;
}

function xcodeVersionFromIncluded(included, xcodeVersionId) {
  return (included || []).find(
    (item) => item?.type === "ciXcodeVersions" && item?.id === xcodeVersionId
  );
}

function redactSecrets(text) {
  return String(text ?? "")
    .replace(/-----BEGIN PRIVATE KEY-----[\s\S]*?-----END PRIVATE KEY-----/g, "[redacted-private-key]")
    .replace(/Bearer\s+[A-Za-z0-9._-]+/g, "Bearer [redacted]");
}

export async function runSetup({
  token,
  appId,
  dryRun = true,
  workflowName = DEFAULT_WORKFLOW_NAME,
  request = ascRequest,
  log = console.log,
} = {}) {
  if (!token) throw new Error("runSetup requires an App Store Connect token.");
  if (!appId) throw new Error("runSetup requires APP_STORE_CONNECT_APP_ID.");

  const print = (line) => log(redactSecrets(line));

  print(`Looking up Xcode Cloud product for app ${appId}…`);
  const ciProduct = await request(
    token,
    `/v1/apps/${encodeURIComponent(appId)}/ciProduct?include=primaryRepositories`
  );
  const productId = ciProduct?.data?.id;
  if (!productId) {
    throw new Error("GET /v1/apps/{id}/ciProduct did not return a ciProduct id.");
  }

  let repositoryId = firstRepositoryId(ciProduct, null);
  if (!repositoryId) {
    const repositories = await getAllPages(
      request,
      token,
      `/v1/ciProducts/${encodeURIComponent(productId)}/primaryRepositories?limit=200`
    );
    repositoryId = firstRepositoryId(ciProduct, repositories);
  }
  if (!repositoryId) {
    throw new Error("Could not resolve the ciProduct primary scmRepository.");
  }

  const workflowsPage = await getAllPages(
    request,
    token,
    `/v1/ciProducts/${encodeURIComponent(productId)}/workflows?include=xcodeVersion,macOsVersion,repository&limit=200`
  );
  if (workflowsPage.truncated) {
    print("WARN: workflow list was truncated.");
  }

  let toolchain;
  try {
    toolchain = selectToolchainWorkflow(workflowsPage.data);
  } catch (err) {
    const candidate =
      findWorkflowByName(workflowsPage.data, TESTFLIGHT_WORKFLOW_NAME) ||
      workflowsPage.data.find((workflow) =>
        String(workflow?.attributes?.name || "")
          .toLowerCase()
          .includes("testflight")
      ) ||
      workflowsPage.data[0];
    if (!candidate?.id) throw err;
    const detailed = await request(
      token,
      `/v1/ciWorkflows/${encodeURIComponent(candidate.id)}?include=xcodeVersion,macOsVersion`
    );
    const detailedWorkflow = detailed?.data;
    if (detailedWorkflow) {
      if (Array.isArray(detailed?.included)) {
        workflowsPage.included.push(...detailed.included);
      }
      const index = workflowsPage.data.findIndex((workflow) => workflow.id === candidate.id);
      if (index >= 0) workflowsPage.data[index] = detailedWorkflow;
    }
    toolchain = selectToolchainWorkflow(workflowsPage.data);
  }
  print(
    `Using toolchain from workflow ${JSON.stringify(toolchain.workflow.attributes?.name || toolchain.workflow.id)} (${toolchain.matchedBy}): Xcode ${toolchain.xcodeVersionId}, macOS ${toolchain.macOsVersionId}`
  );

  let xcodeVersion = xcodeVersionFromIncluded(workflowsPage.included, toolchain.xcodeVersionId);
  let testDestinations = xcodeVersion?.attributes?.testDestinations;
  if (!Array.isArray(testDestinations) || testDestinations.length === 0) {
    xcodeVersion = (
      await request(token, `/v1/ciXcodeVersions/${encodeURIComponent(toolchain.xcodeVersionId)}`)
    )?.data;
    testDestinations = xcodeVersion?.attributes?.testDestinations;
  }
  const testDestination = selectIphoneSimulatorDestination(testDestinations);
  print(
    `Using simulator ${testDestination.deviceTypeName} (${testDestination.runtimeName})`
  );

  let existingWorkflow = findWorkflowByName(workflowsPage.data, workflowName);
  if (existingWorkflow?.id && !Array.isArray(existingWorkflow?.attributes?.actions)) {
    const detailed = await request(
      token,
      `/v1/ciWorkflows/${encodeURIComponent(existingWorkflow.id)}`
    );
    if (detailed?.data) existingWorkflow = detailed.data;
  }
  if (existingWorkflow?.attributes?.isLockedForEditing) {
    throw new Error(
      `Workflow ${JSON.stringify(workflowName)} is locked for editing in App Store Connect.`
    );
  }
  if (existingWorkflow?.id) {
    assertSafeToPatchWorkflow(existingWorkflow);
  }

  const plan = planWorkflowMutation({
    existingWorkflow,
    workflowName,
    productId,
    repositoryId,
    xcodeVersionId: toolchain.xcodeVersionId,
    macOsVersionId: toolchain.macOsVersionId,
    testDestination,
  });

  print(`${plan.method} ${plan.path}`);
  print(JSON.stringify(plan.body, null, 2));

  const summary = {
    dryRun: Boolean(dryRun),
    mutated: false,
    workflowName,
    productId,
    repositoryId,
    existingWorkflowId: existingWorkflow?.id || null,
    toolchain: {
      sourceWorkflowId: toolchain.workflow.id,
      sourceWorkflowName: toolchain.workflow.attributes?.name || null,
      matchedBy: toolchain.matchedBy,
      xcodeVersionId: toolchain.xcodeVersionId,
      macOsVersionId: toolchain.macOsVersionId,
    },
    testDestination,
    plan: {
      method: plan.method,
      path: plan.path,
    },
  };

  if (dryRun) {
    print("dry_run is true: printed the planned mutation and made zero POST/PATCH requests.");
    print(JSON.stringify(summary, null, 2));
    return { ...summary, plan };
  }

  const response = await request(token, plan.path, {
    method: plan.method,
    body: plan.body,
  });
  summary.mutated = true;
  summary.workflowId = response?.data?.id || existingWorkflow?.id || null;
  print(
    `${plan.method} ${plan.path} succeeded` +
      (summary.workflowId ? ` (workflow ${summary.workflowId})` : "")
  );
  print(JSON.stringify(summary, null, 2));
  return { ...summary, plan, response };
}

function required(name) {
  const value = process.env[name];
  if (!value || !value.trim()) {
    throw new Error(`Missing required env var: ${name}`);
  }
  return value.trim();
}

function explainFailure(err) {
  const message = err?.message || String(err);
  if (err instanceof AscApiError && err.status === 401) {
    return `${message}\nThe issuer id, key id, or private key was rejected. Confirm the .p8 matches APP_STORE_CONNECT_KEY_ID.`;
  }
  if (err instanceof AscApiError && err.status === 403) {
    return `${message}\nThe API key role must be App Manager or Admin, and Xcode Cloud access must be enabled for this key.`;
  }
  return message;
}

async function main() {
  const options = readOptions(process.env, process.argv.slice(2));
  const issuerId = required("APP_STORE_CONNECT_ISSUER_ID");
  const keyId = required("APP_STORE_CONNECT_KEY_ID");
  const privateKey = required("APP_STORE_CONNECT_PRIVATE_KEY");
  const appId = required("APP_STORE_CONNECT_APP_ID");
  const token = makeAscToken({ issuerId, keyId, privateKeyPem: privateKey });
  await runSetup({
    token,
    appId,
    dryRun: options.dryRun,
    workflowName: options.workflowName,
  });
}

const invokedDirectly = (() => {
  if (!process.argv[1]) return false;
  try {
    return resolve(fileURLToPath(import.meta.url)) === resolve(process.argv[1]);
  } catch {
    return import.meta.url === pathToFileURL(process.argv[1]).href;
  }
})();

if (invokedDirectly) {
  main().catch((err) => {
    console.error(redactSecrets(explainFailure(err)));
    process.exitCode = 1;
  });
}
