import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { afterEach, describe, it, mock } from "node:test";
import { fileURLToPath } from "node:url";

import {
  DEFAULT_WORKFLOW_NAME,
  IOS_PATH_MATCHERS,
  PR_TEST_PLAN_NAME,
  buildCreatePayload,
  buildPullRequestStartCondition,
  buildTestAction,
  buildUpdatePayload,
  parseDryRun,
  planWorkflowMutation,
  readOptions,
  runSetup,
  selectIphoneSimulatorDestination,
  selectToolchainWorkflow,
  validateFitLogPrTestPlan,
  validateFitLogScheme,
} from "./setup-xcode-cloud-pr.mjs";

const REPO_ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", "..");

afterEach(() => {
  mock.restoreAll();
});

const SAMPLE_DESTINATION = {
  kind: "SIMULATOR",
  deviceTypeName: "iPhone 17 Pro",
  deviceTypeIdentifier: "com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro",
  runtimeName: "iOS 26.0",
  runtimeIdentifier: "com.apple.CoreSimulator.SimRuntime.iOS-26-0",
};

const SAMPLE_XCODE_DESTINATIONS = [
  {
    deviceTypeName: "iPhone 16",
    deviceTypeIdentifier: "com.apple.CoreSimulator.SimDeviceType.iPhone-16",
    kind: "SIMULATOR",
    availableRuntimes: [
      {
        runtimeName: "iOS 18.5",
        runtimeIdentifier: "com.apple.CoreSimulator.SimRuntime.iOS-18-5",
      },
    ],
  },
  {
    deviceTypeName: "iPhone 17 Pro",
    deviceTypeIdentifier: "com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro",
    kind: "SIMULATOR",
    availableRuntimes: [
      {
        runtimeName: "iOS 26.0",
        runtimeIdentifier: "com.apple.CoreSimulator.SimRuntime.iOS-26-0",
      },
      {
        runtimeName: "iOS 26.1",
        runtimeIdentifier: "com.apple.CoreSimulator.SimRuntime.iOS-26-1",
      },
    ],
  },
  {
    deviceTypeName: "Mac",
    deviceTypeIdentifier: "mac",
    kind: "MAC",
    availableRuntimes: [
      {
        runtimeName: "Same as Selected macOS Version",
        runtimeIdentifier: "builder",
      },
    ],
  },
];

function toolchainFixture() {
  return {
    xcodeVersionId: "Xcode26A:stable",
    macOsVersionId: "25A:stable",
    testDestination: SAMPLE_DESTINATION,
  };
}

describe("parseDryRun / readOptions", () => {
  it("defaults dry-run to true so a local run cannot mutate App Store Connect", () => {
    assert.equal(parseDryRun(undefined), true);
    assert.equal(parseDryRun(""), true);
    assert.equal(readOptions({}, []).dryRun, true);
    assert.equal(readOptions({ DRY_RUN: "true" }, []).dryRun, true);
    assert.equal(readOptions({ DRY_RUN: "false" }, []).dryRun, false);
    assert.equal(readOptions({}, ["--dry-run"]).dryRun, true);
    assert.equal(readOptions({ DRY_RUN: "false" }, ["--dry-run"]).dryRun, true);
  });

  it("reads workflow_name from env or --workflow-name", () => {
    assert.equal(readOptions({}, []).workflowName, DEFAULT_WORKFLOW_NAME);
    assert.equal(
      readOptions({ ASC_WORKFLOW_NAME: "PR Tests" }, []).workflowName,
      "PR Tests"
    );
    assert.equal(
      readOptions({}, ["--workflow-name", "Custom PR"]).workflowName,
      "Custom PR"
    );
  });
});

describe("pullRequestStartCondition", () => {
  it("starts for any source branch into exact main, auto-cancels, and matches iOS paths", () => {
    const condition = buildPullRequestStartCondition();
    assert.equal(condition.source.isAllMatch, true);
    assert.equal(condition.source.patterns, undefined);
    assert.equal(condition.destination.isAllMatch, false);
    assert.deepEqual(condition.destination.patterns, [
      { pattern: "main", isPrefix: false },
    ]);
    assert.equal(condition.autoCancel, true);
    assert.equal(condition.filesAndFoldersRule.mode, "START_IF_ANY_FILE_MATCHES");
    assert.deepEqual(condition.filesAndFoldersRule.matchers, IOS_PATH_MATCHERS);

    const directories = condition.filesAndFoldersRule.matchers
      .map((matcher) => matcher.directory)
      .filter(Boolean);
    const fileNames = condition.filesAndFoldersRule.matchers
      .map((matcher) => matcher.fileName)
      .filter(Boolean);
    for (const directory of [
      "FitLog",
      "FitLogTests",
      "FitLogUITests",
      "FitLogWidgets",
      "FitLogLiveActivityExtension",
      "Shared",
      "FitLog.xcodeproj",
      "Config",
    ]) {
      assert.ok(directories.includes(directory), `missing directory matcher ${directory}`);
    }
    assert.ok(fileNames.includes("FitLogPR.xctestplan"));
    assert.ok(fileNames.includes("Configuration.storekit"));
    for (const matcher of condition.filesAndFoldersRule.matchers) {
      const keys = Object.keys(matcher);
      assert.ok(
        keys.every((key) => ["directory", "fileExtension", "fileName"].includes(key)),
        `unexpected matcher keys: ${keys.join(",")}`
      );
    }
  });
});

describe("TEST action configuration", () => {
  it("runs FitLogPR on one required iPhone simulator and has no archive or TestFlight action", () => {
    const action = buildTestAction({ testDestination: SAMPLE_DESTINATION });
    assert.equal(action.name, "Test - iOS");
    assert.equal(action.actionType, "TEST");
    assert.equal(action.platform, "IOS");
    assert.equal(action.scheme, "FitLog");
    assert.equal(action.isRequiredToPass, true);
    assert.equal(action.testConfiguration.kind, "SPECIFIC_TEST_PLANS");
    assert.equal(action.testConfiguration.testPlanName, PR_TEST_PLAN_NAME);
    assert.equal(action.testConfiguration.testDestinations.length, 1);
    assert.deepEqual(action.testConfiguration.testDestinations[0], SAMPLE_DESTINATION);
    assert.equal(action.buildDistributionAudience, undefined);
    assert.notEqual(action.actionType, "ARCHIVE");
  });
});

describe("payload construction / POST vs PATCH idempotency", () => {
  it("builds a POST /v1/ciWorkflows payload when PR Tests is missing", () => {
    const plan = planWorkflowMutation({
      existingWorkflow: null,
      workflowName: "PR Tests",
      productId: "prod-1",
      repositoryId: "repo-1",
      ...toolchainFixture(),
    });
    assert.equal(plan.method, "POST");
    assert.equal(plan.path, "/v1/ciWorkflows");
    assert.equal(plan.body.data.type, "ciWorkflows");
    assert.equal(plan.body.data.id, undefined);
    assert.equal(plan.body.data.attributes.name, "PR Tests");
    assert.equal(plan.body.data.attributes.isEnabled, true);
    assert.equal(plan.body.data.attributes.isLockedForEditing, false);
    assert.equal(plan.body.data.attributes.clean, false);
    assert.equal(plan.body.data.attributes.containerFilePath, "FitLog.xcodeproj");
    assert.equal(plan.body.data.relationships.product.data.id, "prod-1");
    assert.equal(plan.body.data.relationships.repository.data.id, "repo-1");
    assert.equal(plan.body.data.relationships.xcodeVersion.data.id, "Xcode26A:stable");
    assert.equal(plan.body.data.relationships.macOsVersion.data.id, "25A:stable");
    assert.equal(plan.body.data.attributes.actions.length, 1);
    assert.equal(plan.body.data.attributes.actions[0].actionType, "TEST");
    assert.equal(
      plan.body.data.attributes.actions.some((action) => action.actionType === "ARCHIVE"),
      false
    );
  });

  it("builds a PATCH /v1/ciWorkflows/{id} payload when PR Tests already exists", () => {
    const plan = planWorkflowMutation({
      existingWorkflow: {
        id: "wf-pr",
        attributes: {
          name: "PR Tests",
          actions: [{ name: "Test - iOS", actionType: "TEST" }],
        },
      },
      workflowName: "PR Tests",
      productId: "prod-1",
      repositoryId: "repo-1",
      ...toolchainFixture(),
    });
    assert.equal(plan.method, "PATCH");
    assert.equal(plan.path, "/v1/ciWorkflows/wf-pr");
    assert.equal(plan.body.data.type, "ciWorkflows");
    assert.equal(plan.body.data.id, "wf-pr");
    assert.equal(plan.body.data.attributes.name, "PR Tests");
    assert.equal(plan.body.data.attributes.pullRequestStartCondition.autoCancel, true);
    assert.equal(plan.body.data.relationships.xcodeVersion.data.id, "Xcode26A:stable");
    assert.equal(plan.body.data.relationships.macOsVersion.data.id, "25A:stable");
    assert.equal(plan.body.data.relationships.product, undefined);
  });

  it("create and update helpers emit the same TEST-only attributes", () => {
    const created = buildCreatePayload({
      workflowName: "PR Tests",
      productId: "prod-1",
      repositoryId: "repo-1",
      ...toolchainFixture(),
    });
    const updated = buildUpdatePayload({
      workflowId: "wf-pr",
      workflowName: "PR Tests",
      ...toolchainFixture(),
    });
    assert.deepEqual(created.data.attributes.actions, updated.data.attributes.actions);
    assert.deepEqual(
      created.data.attributes.pullRequestStartCondition,
      updated.data.attributes.pullRequestStartCondition
    );
  });
});

describe("toolchain lookup from existing TestFlight workflow", () => {
  const workflows = [
    {
      id: "wf-old",
      attributes: { name: "Default", lastModifiedDate: "2026-01-01T00:00:00.000Z" },
      relationships: {
        xcodeVersion: { data: { type: "ciXcodeVersions", id: "Xcode-old" } },
        macOsVersion: { data: { type: "ciMacOsVersions", id: "mac-old" } },
      },
    },
    {
      id: "wf-tf",
      attributes: { name: "TestFlight", lastModifiedDate: "2026-06-01T00:00:00.000Z" },
      relationships: {
        xcodeVersion: { data: { type: "ciXcodeVersions", id: "Xcode26A:stable" } },
        macOsVersion: { data: { type: "ciMacOsVersions", id: "25A:stable" } },
      },
    },
    {
      id: "wf-newer",
      attributes: { name: "Nightly Archive", lastModifiedDate: "2026-12-01T00:00:00.000Z" },
      relationships: {
        xcodeVersion: { data: { type: "ciXcodeVersions", id: "Xcode-nightly" } },
        macOsVersion: { data: { type: "ciMacOsVersions", id: "mac-nightly" } },
      },
    },
  ];

  it("prefers the TestFlight workflow xcodeVersion and macOsVersion", () => {
    const selected = selectToolchainWorkflow(workflows);
    assert.equal(selected.workflow.id, "wf-tf");
    assert.equal(selected.xcodeVersionId, "Xcode26A:stable");
    assert.equal(selected.macOsVersionId, "25A:stable");
    assert.equal(selected.matchedBy, "testflight");
  });

  it("falls back to a slightly different TestFlight name", () => {
    const selected = selectToolchainWorkflow([
      {
        id: "wf-tf2",
        attributes: { name: "FitLog TestFlight", lastModifiedDate: "2026-03-01T00:00:00.000Z" },
        relationships: {
          xcodeVersion: { data: { type: "ciXcodeVersions", id: "Xcode-tf2" } },
          macOsVersion: { data: { type: "ciMacOsVersions", id: "mac-tf2" } },
        },
      },
      workflows[2],
    ]);
    assert.equal(selected.workflow.id, "wf-tf2");
    assert.equal(selected.xcodeVersionId, "Xcode-tf2");
    assert.equal(selected.macOsVersionId, "mac-tf2");
  });

  it("falls back to the latest workflow that has both toolchain relationships", () => {
    const selected = selectToolchainWorkflow([workflows[0], workflows[2]]);
    assert.equal(selected.workflow.id, "wf-newer");
    assert.equal(selected.xcodeVersionId, "Xcode-nightly");
    assert.equal(selected.macOsVersionId, "mac-nightly");
    assert.equal(selected.matchedBy, "latest");
  });

  it("picks a single iPhone simulator destination from Xcode version testDestinations", () => {
    const destination = selectIphoneSimulatorDestination(SAMPLE_XCODE_DESTINATIONS);
    assert.equal(destination.kind, "SIMULATOR");
    assert.equal(destination.deviceTypeName, "iPhone 17 Pro");
    assert.equal(destination.runtimeName, "iOS 26.1");
    assert.equal(
      destination.deviceTypeIdentifier,
      "com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro"
    );
    assert.equal(
      destination.runtimeIdentifier,
      "com.apple.CoreSimulator.SimRuntime.iOS-26-1"
    );
  });
});

describe("dry_run makes zero mutating POST/PATCH requests", () => {
  it("discovers with GET only and prints the planned mutation", async () => {
    const calls = [];
    const request = async (token, urlOrPath, options = {}) => {
      const method = options.method || "GET";
      calls.push({ method, path: urlOrPath, body: options.body });
      if (method !== "GET") {
        throw new Error(`mutating ${method} ${urlOrPath} is not allowed in dry-run`);
      }
      if (urlOrPath === "/v1/apps/app-1/ciProduct?include=primaryRepositories") {
        return {
          data: {
            type: "ciProducts",
            id: "prod-1",
            relationships: {
              primaryRepositories: {
                data: [{ type: "scmRepositories", id: "repo-1" }],
              },
            },
          },
          included: [
            {
              type: "scmRepositories",
              id: "repo-1",
              attributes: { repositoryName: "FitLog", ownerName: "cianfrocco4" },
            },
          ],
        };
      }
      if (urlOrPath.startsWith("/v1/ciProducts/prod-1/workflows")) {
        return {
          data: [
            {
              type: "ciWorkflows",
              id: "wf-tf",
              attributes: { name: "TestFlight", lastModifiedDate: "2026-06-01T00:00:00.000Z" },
              relationships: {
                xcodeVersion: { data: { type: "ciXcodeVersions", id: "Xcode26A:stable" } },
                macOsVersion: { data: { type: "ciMacOsVersions", id: "25A:stable" } },
                repository: { data: { type: "scmRepositories", id: "repo-1" } },
              },
            },
          ],
          included: [
            {
              type: "ciXcodeVersions",
              id: "Xcode26A:stable",
              attributes: {
                name: "Xcode 26",
                version: "26.0",
                testDestinations: SAMPLE_XCODE_DESTINATIONS,
              },
            },
            {
              type: "ciMacOsVersions",
              id: "25A:stable",
              attributes: { name: "macOS Tahoe", version: "26.0" },
            },
          ],
        };
      }
      if (urlOrPath === "/v1/ciXcodeVersions/Xcode26A:stable") {
        return {
          data: {
            type: "ciXcodeVersions",
            id: "Xcode26A:stable",
            attributes: { testDestinations: SAMPLE_XCODE_DESTINATIONS },
          },
        };
      }
      throw new Error(`unexpected GET ${urlOrPath}`);
    };

    const logs = [];
    const result = await runSetup({
      token: "test-token",
      appId: "app-1",
      dryRun: true,
      workflowName: "PR Tests",
      request,
      log: (line) => logs.push(String(line)),
    });

    assert.equal(result.dryRun, true);
    assert.equal(result.mutated, false);
    assert.equal(result.plan.method, "POST");
    assert.equal(result.plan.path, "/v1/ciWorkflows");
    assert.ok(calls.length > 0);
    assert.ok(calls.every((call) => call.method === "GET"));
    assert.equal(
      calls.some((call) => call.method === "POST" || call.method === "PATCH"),
      false
    );
    const printed = logs.join("\n");
    assert.match(printed, /POST/);
    assert.match(printed, /\/v1\/ciWorkflows/);
    assert.match(printed, /"name": "PR Tests"/);
    assert.doesNotMatch(printed, /test-token/);
    assert.doesNotMatch(printed, /PRIVATE KEY/);
  });

  it("plans PATCH in dry-run when PR Tests already exists, still without writes", async () => {
    const calls = [];
    const request = async (_token, urlOrPath, options = {}) => {
      const method = options.method || "GET";
      calls.push({ method, path: urlOrPath });
      if (method !== "GET") {
        throw new Error(`mutating ${method} is not allowed in dry-run`);
      }
      if (urlOrPath.startsWith("/v1/apps/")) {
        return {
          data: { type: "ciProducts", id: "prod-1" },
          included: [],
        };
      }
      if (urlOrPath.startsWith("/v1/ciProducts/prod-1/primaryRepositories")) {
        return {
          data: [{ type: "scmRepositories", id: "repo-1", attributes: { repositoryName: "FitLog" } }],
        };
      }
      if (urlOrPath.startsWith("/v1/ciProducts/prod-1/workflows")) {
        return {
          data: [
            {
              type: "ciWorkflows",
              id: "wf-tf",
              attributes: { name: "TestFlight" },
              relationships: {
                xcodeVersion: { data: { type: "ciXcodeVersions", id: "Xcode26A:stable" } },
                macOsVersion: { data: { type: "ciMacOsVersions", id: "25A:stable" } },
              },
            },
            {
              type: "ciWorkflows",
              id: "wf-pr",
              attributes: {
                name: "PR Tests",
                actions: [{ name: "Test - iOS", actionType: "TEST" }],
              },
              relationships: {
                xcodeVersion: { data: { type: "ciXcodeVersions", id: "Xcode26A:stable" } },
                macOsVersion: { data: { type: "ciMacOsVersions", id: "25A:stable" } },
              },
            },
          ],
          included: [
            {
              type: "ciXcodeVersions",
              id: "Xcode26A:stable",
              attributes: { testDestinations: SAMPLE_XCODE_DESTINATIONS },
            },
          ],
        };
      }
      if (urlOrPath === "/v1/ciXcodeVersions/Xcode26A:stable") {
        return {
          data: {
            attributes: { testDestinations: SAMPLE_XCODE_DESTINATIONS },
          },
        };
      }
      throw new Error(`unexpected GET ${urlOrPath}`);
    };

    const result = await runSetup({
      token: "secret-token",
      appId: "app-1",
      dryRun: true,
      workflowName: "PR Tests",
      request,
      log: () => {},
    });
    assert.equal(result.plan.method, "PATCH");
    assert.equal(result.plan.path, "/v1/ciWorkflows/wf-pr");
    assert.ok(calls.every((call) => call.method === "GET"));
  });

  it("POSTs once when dry_run is false and PR Tests is missing", async () => {
    const calls = [];
    const request = async (_token, urlOrPath, options = {}) => {
      const method = options.method || "GET";
      calls.push({ method, path: urlOrPath, body: options.body });
      if (urlOrPath.startsWith("/v1/apps/")) {
        return {
          data: {
            type: "ciProducts",
            id: "prod-1",
            relationships: {
              primaryRepositories: { data: [{ type: "scmRepositories", id: "repo-1" }] },
            },
          },
        };
      }
      if (urlOrPath.startsWith("/v1/ciProducts/prod-1/workflows")) {
        return {
          data: [
            {
              type: "ciWorkflows",
              id: "wf-tf",
              attributes: { name: "TestFlight" },
              relationships: {
                xcodeVersion: { data: { type: "ciXcodeVersions", id: "Xcode26A:stable" } },
                macOsVersion: { data: { type: "ciMacOsVersions", id: "25A:stable" } },
              },
            },
          ],
          included: [
            {
              type: "ciXcodeVersions",
              id: "Xcode26A:stable",
              attributes: { testDestinations: SAMPLE_XCODE_DESTINATIONS },
            },
          ],
        };
      }
      if (method === "POST" && urlOrPath === "/v1/ciWorkflows") {
        return { data: { type: "ciWorkflows", id: "wf-new" } };
      }
      throw new Error(`unexpected ${method} ${urlOrPath}`);
    };

    const result = await runSetup({
      token: "secret-token",
      appId: "app-1",
      dryRun: false,
      workflowName: "PR Tests",
      request,
      log: () => {},
    });
    assert.equal(result.mutated, true);
    assert.equal(result.workflowId, "wf-new");
    assert.equal(calls.filter((call) => call.method === "POST").length, 1);
    assert.equal(calls.filter((call) => call.method === "PATCH").length, 0);
    const post = calls.find((call) => call.method === "POST");
    assert.equal(post.body.data.attributes.actions[0].testConfiguration.testPlanName, "FitLogPR");
  });
});

function archiveWorkflowFixture() {
  return {
    type: "ciWorkflows",
    id: "wf-tf",
    attributes: {
      name: "PR Tests",
      actions: [
        {
          name: "Archive - iOS",
          actionType: "ARCHIVE",
          platform: "IOS",
          scheme: "FitLog",
        },
      ],
    },
    relationships: {
      xcodeVersion: { data: { type: "ciXcodeVersions", id: "Xcode26A:stable" } },
      macOsVersion: { data: { type: "ciMacOsVersions", id: "25A:stable" } },
    },
  };
}

function testOnlyWorkflowFixture() {
  return {
    type: "ciWorkflows",
    id: "wf-pr",
    attributes: {
      name: "PR Tests",
      actions: [
        {
          name: "Test - iOS",
          actionType: "TEST",
          platform: "IOS",
          scheme: "FitLog",
        },
      ],
    },
    relationships: {
      xcodeVersion: { data: { type: "ciXcodeVersions", id: "Xcode26A:stable" } },
      macOsVersion: { data: { type: "ciMacOsVersions", id: "25A:stable" } },
    },
  };
}

function toolchainWorkflowFixture() {
  return {
    type: "ciWorkflows",
    id: "wf-tf-source",
    attributes: { name: "TestFlight", lastModifiedDate: "2026-06-01T00:00:00.000Z" },
    relationships: {
      xcodeVersion: { data: { type: "ciXcodeVersions", id: "Xcode26A:stable" } },
      macOsVersion: { data: { type: "ciMacOsVersions", id: "25A:stable" } },
    },
  };
}

function makeWorkflowRequest({ existingWorkflow, allowMutations = false, calls }) {
  return async (_token, urlOrPath, options = {}) => {
    const method = options.method || "GET";
    calls.push({ method, path: urlOrPath, body: options.body });
    if (!allowMutations && method !== "GET") {
      throw new Error(`mutating ${method} ${urlOrPath} is not allowed`);
    }
    if (urlOrPath.startsWith("/v1/apps/")) {
      return {
        data: {
          type: "ciProducts",
          id: "prod-1",
          relationships: {
            primaryRepositories: { data: [{ type: "scmRepositories", id: "repo-1" }] },
          },
        },
      };
    }
    if (urlOrPath.startsWith("/v1/ciProducts/prod-1/workflows")) {
      return {
        data: [toolchainWorkflowFixture(), existingWorkflow].filter(Boolean),
        included: [
          {
            type: "ciXcodeVersions",
            id: "Xcode26A:stable",
            attributes: { testDestinations: SAMPLE_XCODE_DESTINATIONS },
          },
        ],
      };
    }
    if (urlOrPath === "/v1/ciXcodeVersions/Xcode26A:stable") {
      return {
        data: {
          attributes: { testDestinations: SAMPLE_XCODE_DESTINATIONS },
        },
      };
    }
    if (method === "PATCH" && existingWorkflow && urlOrPath === `/v1/ciWorkflows/${existingWorkflow.id}`) {
      return { data: { type: "ciWorkflows", id: existingWorkflow.id } };
    }
    throw new Error(`unexpected ${method} ${urlOrPath}`);
  };
}

describe("ARCHIVE workflow safety guard", () => {
  it("refuses to PATCH a workflow that contains an ARCHIVE action and makes zero mutating requests", async () => {
    const calls = [];
    await assert.rejects(
      () =>
        runSetup({
          token: "secret-token",
          appId: "app-1",
          dryRun: false,
          workflowName: "PR Tests",
          request: makeWorkflowRequest({
            existingWorkflow: archiveWorkflowFixture(),
            allowMutations: false,
            calls,
          }),
          log: () => {},
        }),
      /ARCHIVE/
    );
    assert.ok(calls.length > 0);
    assert.ok(calls.every((call) => call.method === "GET"));
    assert.equal(
      calls.some((call) => call.method === "POST" || call.method === "PATCH"),
      false
    );
  });

  it("refuses to plan a dry-run PATCH against an ARCHIVE workflow", async () => {
    const calls = [];
    await assert.rejects(
      () =>
        runSetup({
          token: "secret-token",
          appId: "app-1",
          dryRun: true,
          workflowName: "PR Tests",
          request: makeWorkflowRequest({
            existingWorkflow: archiveWorkflowFixture(),
            allowMutations: false,
            calls,
          }),
          log: () => {},
        }),
      /ARCHIVE/
    );
    assert.ok(calls.every((call) => call.method === "GET"));
  });

  it("PATCHes a TEST-only workflow such as PR Tests", async () => {
    const calls = [];
    const existingWorkflow = testOnlyWorkflowFixture();
    const result = await runSetup({
      token: "secret-token",
      appId: "app-1",
      dryRun: false,
      workflowName: "PR Tests",
      request: makeWorkflowRequest({
        existingWorkflow,
        allowMutations: true,
        calls,
      }),
      log: () => {},
    });
    assert.equal(result.mutated, true);
    assert.equal(result.workflowId, "wf-pr");
    assert.equal(result.plan.method, "PATCH");
    assert.equal(calls.filter((call) => call.method === "PATCH").length, 1);
    assert.equal(calls.filter((call) => call.method === "POST").length, 0);
    const patch = calls.find((call) => call.method === "PATCH");
    assert.equal(patch.path, "/v1/ciWorkflows/wf-pr");
    assert.equal(patch.body.data.attributes.actions[0].actionType, "TEST");
    assert.equal(
      patch.body.data.attributes.actions.some((action) => action.actionType === "ARCHIVE"),
      false
    );
  });
});

describe("FitLogPR.xctestplan and FitLog.xcscheme", () => {
  it("runs FitLogTests only and matches the FitLog.xctestplan unit-test identifier", () => {
    const plan = JSON.parse(readFileSync(join(REPO_ROOT, "FitLogPR.xctestplan"), "utf8"));
    const fullPlan = JSON.parse(readFileSync(join(REPO_ROOT, "FitLog.xctestplan"), "utf8"));
    const result = validateFitLogPrTestPlan(plan, fullPlan);
    assert.equal(result.ok, true, result.errors.join("; "));

    const names = plan.testTargets.map((entry) => entry.target.name);
    assert.deepEqual(names, ["FitLogTests"]);
    assert.equal(
      plan.testTargets.find((entry) => entry.target.name === "FitLogTests").target.identifier,
      fullPlan.testTargets.find((entry) => entry.target.name === "FitLogTests").target.identifier
    );
    assert.equal(
      plan.testTargets.find((entry) => entry.target.name === "FitLogTests").target.containerPath,
      fullPlan.testTargets.find((entry) => entry.target.name === "FitLogTests").target.containerPath
    );
    assert.ok(
      fullPlan.testTargets.some((entry) => entry.target.name === "FitLogUITests"),
      "FitLog.xctestplan must still include FitLogUITests for pre-release runs"
    );
  });

  it("rejects a FitLogPR plan that still includes FitLogUITests", () => {
    const fullPlan = JSON.parse(readFileSync(join(REPO_ROOT, "FitLog.xctestplan"), "utf8"));
    const plan = {
      testTargets: [
        {
          target: fullPlan.testTargets.find((entry) => entry.target.name === "FitLogTests").target,
        },
        {
          target: fullPlan.testTargets.find((entry) => entry.target.name === "FitLogUITests").target,
        },
      ],
    };
    const result = validateFitLogPrTestPlan(plan, fullPlan);
    assert.equal(result.ok, false);
    assert.ok(result.errors.some((error) => error.includes("FitLogUITests")));
  });

  it("keeps FitLog.xctestplan as the scheme default and also references FitLogPR.xctestplan", () => {
    const scheme = readFileSync(
      join(REPO_ROOT, "FitLog.xcodeproj/xcshareddata/xcschemes/FitLog.xcscheme"),
      "utf8"
    );
    const result = validateFitLogScheme(scheme);
    assert.equal(result.ok, true, result.errors.join("; "));
    assert.match(
      scheme,
      /<TestPlanReference\s+reference = "container:FitLog\.xctestplan"\s+default = "YES">/
    );
    assert.match(scheme, /reference = "container:FitLogPR\.xctestplan"/);
    assert.doesNotMatch(
      scheme,
      /reference = "container:FitLogPR\.xctestplan"\s+default = "YES"/
    );
  });
});
