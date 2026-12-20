import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  addTesterToGroupPayload,
  buildSummary,
  createTesterPayload,
  findGroupByName,
  findTesterByEmail,
  testerBelongsToApp,
  formatAddTesterPlan,
  formatBetaGroups,
  invitationPayload,
  isAlreadyInGroupError,
  isAlreadyInvitedError,
  isExistingTesterError,
  normalizeBetaGroup,
  planAddTester,
  readOptions,
  selectBetaGroup,
  selectDefaultBetaGroup,
  shouldSendInvite,
  testerGroupMembershipPath,
  testerLookupPaths,
  validateEmail,
} from "./logic.mjs";

function group(overrides = {}) {
  return {
    id: "group-1",
    name: "External",
    isInternalGroup: false,
    testerCount: 3,
    ...overrides,
  };
}

describe("readOptions", () => {
  it("defaults to list-groups and dry_run false", () => {
    const options = readOptions({});
    assert.equal(options.action, "list-groups");
    assert.equal(options.dryRun, false);
    assert.equal(options.email, null);
    assert.equal(options.groupName, null);
  });

  it("requires a trimmed, valid email for add-tester", () => {
    assert.throws(() => readOptions({ ASC_ACTION: "add-tester" }), /email is required/);
    assert.throws(
      () => readOptions({ ASC_ACTION: "add-tester", ASC_EMAIL: "  not-an-email  " }),
      /not a valid address/
    );
    const options = readOptions({
      ASC_ACTION: "add-tester",
      ASC_EMAIL: "  Pat.Tester@Example.com  ",
      ASC_FIRST_NAME: "  Pat  ",
      ASC_LAST_NAME: " Tester ",
      ASC_GROUP_NAME: "  Friends  ",
      ASC_DRY_RUN: "true",
    });
    assert.equal(options.email, "Pat.Tester@Example.com");
    assert.equal(options.firstName, "Pat");
    assert.equal(options.lastName, "Tester");
    assert.equal(options.groupName, "Friends");
    assert.equal(options.dryRun, true);
  });

  it("rejects an unknown action or dry-run value", () => {
    assert.throws(() => readOptions({ ASC_ACTION: "remove-tester" }), /list-groups or add-tester/);
    assert.throws(() => readOptions({ ASC_DRY_RUN: "maybe" }), /ASC_DRY_RUN must be 1 or 0/);
  });
});

describe("validateEmail", () => {
  it("trims and accepts a normal address", () => {
    assert.deepEqual(validateEmail("  a@b.co  "), { ok: true, email: "a@b.co", error: null });
  });
});

describe("beta group selection", () => {
  const groups = [
    group({ id: "int", name: "App Store Connect Users", isInternalGroup: true, testerCount: 8 }),
    group({ id: "small", name: "Friends", isInternalGroup: false, testerCount: 2 }),
    group({ id: "big", name: "Public Beta", isInternalGroup: false, testerCount: 40 }),
  ];

  it("matches group_name case-insensitively and lists available names on miss", () => {
    assert.equal(findGroupByName(groups, "public beta").id, "big");
    const selected = selectBetaGroup(groups, "PUBLIC BETA");
    assert.equal(selected.ok, true);
    assert.equal(selected.group.id, "big");
    const missing = selectBetaGroup(groups, "Missing");
    assert.equal(missing.ok, false);
    assert.match(missing.reason, /Public Beta/);
    assert.match(missing.reason, /Friends/);
  });

  it("prefers the external group with the most testers", () => {
    const selected = selectDefaultBetaGroup(groups);
    assert.equal(selected.group.id, "big");
    assert.equal(selected.rule, "external-most-testers");
  });

  it("falls back to the first external group, then the first internal group", () => {
    const uncounted = [
      group({ id: "int", name: "Internal", isInternalGroup: true, testerCount: null }),
      group({ id: "ext-a", name: "A", isInternalGroup: false, testerCount: null }),
      group({ id: "ext-b", name: "B", isInternalGroup: false, testerCount: null }),
    ];
    assert.equal(selectDefaultBetaGroup(uncounted).group.id, "ext-a");
    assert.equal(selectDefaultBetaGroup(uncounted).rule, "first-external");

    const partial = [
      group({ id: "small", name: "Friends", isInternalGroup: false, testerCount: 2 }),
      group({ id: "unknown", name: "Public Beta", isInternalGroup: false, testerCount: null }),
    ];
    assert.equal(selectDefaultBetaGroup(partial).group.id, "small");
    assert.equal(selectDefaultBetaGroup(partial).rule, "first-external");

    const internalOnly = [
      group({ id: "int-1", name: "Internal", isInternalGroup: true, testerCount: 1 }),
    ];
    assert.equal(selectDefaultBetaGroup(internalOnly).group.id, "int-1");
    assert.equal(selectDefaultBetaGroup(internalOnly).rule, "first-internal");
  });

  it("prints ids, names, and isInternalGroup", () => {
    const text = formatBetaGroups(groups);
    assert.match(text, /id=int name="App Store Connect Users" isInternalGroup=true/);
    assert.match(text, /id=big name="Public Beta" isInternalGroup=false/);
  });

  it("normalizes Apple beta group resources", () => {
    const normalized = normalizeBetaGroup({
      id: "g1",
      attributes: { name: "QA", isInternalGroup: false },
    });
    assert.deepEqual(normalized, {
      id: "g1",
      name: "QA",
      isInternalGroup: false,
      testerCount: null,
    });
  });
});

describe("planAddTester", () => {
  const groups = [
    group({ id: "int", name: "Internal", isInternalGroup: true, testerCount: 4 }),
    group({ id: "ext", name: "External", isInternalGroup: false, testerCount: 12 }),
  ];

  it("plans a create when the tester does not exist", () => {
    const planned = planAddTester({
      groups,
      email: "new@example.com",
      firstName: "New",
      lastName: "Tester",
      dryRun: true,
    });
    assert.equal(planned.ok, true);
    assert.equal(planned.plan.groupId, "ext");
    assert.equal(planned.plan.testerExists, false);
    assert.equal(planned.plan.status, "planned");
    assert.equal(planned.plan.intendedMutations[0].path, "/v1/betaTesters");
    assert.deepEqual(planned.plan.intendedMutations[0].payload, createTesterPayload({
      email: "new@example.com",
      firstName: "New",
      lastName: "Tester",
      groupId: "ext",
    }));
    const text = formatAddTesterPlan(planned.plan);
    assert.match(text, /Tester exists: no/);
    assert.match(text, /POST \/v1\/betaTesters/);
  });

  it("plans a group assignment and invite when the tester already exists", () => {
    const planned = planAddTester({
      groups,
      groupName: "external",
      email: "old@example.com",
      tester: {
        id: "tester-9",
        email: "old@example.com",
        state: "INVITED",
        groupIds: ["int"],
      },
      dryRun: false,
    });
    assert.equal(planned.plan.testerExists, true);
    assert.equal(planned.plan.alreadyInGroup, false);
    assert.equal(planned.plan.status, "added");
    assert.equal(
      planned.plan.intendedMutations[0].path,
      "/v1/betaGroups/ext/relationships/betaTesters"
    );
    assert.deepEqual(
      planned.plan.intendedMutations[0].payload,
      addTesterToGroupPayload("tester-9")
    );
    assert.equal(planned.plan.intendedMutations[1].path, "/v1/betaTesterInvitations");
  });

  it("is a no-op assignment when the tester is already in the group", () => {
    const planned = planAddTester({
      groups,
      groupName: "External",
      email: "old@example.com",
      tester: {
        id: "tester-9",
        email: "old@example.com",
        state: "ACCEPTED",
        groupIds: ["ext"],
      },
    });
    assert.equal(planned.plan.alreadyInGroup, true);
    assert.equal(planned.plan.inviteNeeded, false);
    assert.deepEqual(planned.plan.intendedMutations, []);
    assert.equal(planned.plan.status, "already-in-group");
  });
});

describe("payloads and invite helpers", () => {
  it("omits empty names on create and builds invitation relationships", () => {
    assert.deepEqual(createTesterPayload({
      email: "a@b.co",
      firstName: null,
      lastName: null,
      groupId: "g1",
    }), {
      data: {
        type: "betaTesters",
        attributes: { email: "a@b.co" },
        relationships: { betaGroups: { data: [{ type: "betaGroups", id: "g1" }] } },
      },
    });
    assert.deepEqual(invitationPayload({ appId: "app-1", testerId: "t1" }), {
      data: {
        type: "betaTesterInvitations",
        relationships: {
          app: { data: { type: "apps", id: "app-1" } },
          betaTester: { data: { type: "betaTesters", id: "t1" } },
        },
      },
    });
  });

  it("looks up testers by email with and without the app filter", () => {
    assert.deepEqual(testerLookupPaths("a@b.co", "app 1"), [
      "/v1/betaTesters?filter[email]=a%40b.co&filter[apps]=app%201&limit=50",
      "/v1/betaTesters?filter[email]=a%40b.co&include=apps&limit=50",
    ]);
    assert.equal(
      findTesterByEmail([{ email: "A@B.co", id: "t1" }], "a@b.co").id,
      "t1"
    );
    const otherApp = { email: "a@b.co", id: "other", appIds: ["app-2"] };
    const thisApp = { email: "a@b.co", id: "mine", appIds: ["app-1"] };
    assert.equal(findTesterByEmail([otherApp, thisApp], "a@b.co", { appId: "app-1" }).id, "mine");
    assert.equal(findTesterByEmail([otherApp], "a@b.co", { appId: "app-1" }), null);
    assert.equal(testerBelongsToApp(thisApp, "app-1"), true);
    assert.equal(
      testerGroupMembershipPath("a@b.co", "group 1"),
      "/v1/betaTesters?filter[email]=a%40b.co&filter[betaGroups]=group%201&limit=50"
    );
  });

  it("treats already-in-group and already-invited Apple errors as idempotent", () => {
    assert.equal(isAlreadyInGroupError({
      status: 409,
      message: "ASC 409 POST /v1/betaGroups/g/relationships/betaTesters: ENTITY_ERROR: already associated",
    }), true);
    assert.equal(isAlreadyInGroupError({
      status: 409,
      body: { errors: [{ detail: "The tester is not associated with this group and does not exist." }] },
    }), false);
    assert.equal(isAlreadyInvitedError({
      status: 409,
      message: "The tester has already been invited.",
    }), true);
    assert.equal(isAlreadyInvitedError({
      status: 400,
      body: { errors: [{ detail: "Invitation already accepted" }] },
    }), true);
    assert.equal(isAlreadyInvitedError({
      status: 409,
      message: "The user has already accepted the invitation.",
    }), true);
    assert.equal(isAlreadyInvitedError({
      status: 400,
      message: "The invitation email is invalid.",
    }), false);
    assert.equal(isAlreadyInvitedError({
      status: 409,
      message: "ASC 409 POST /v1/betaTesterInvitations: ENTITY_ERROR.CONFLICT: The app already has a pending review.",
    }), false);
    assert.equal(isExistingTesterError({
      status: 409,
      body: { errors: [{ detail: "A beta tester with this email already exists." }] },
    }), true);
    assert.equal(isAlreadyInGroupError({ status: 403, message: "already" }), false);
  });

  it("skips invitations for internal groups and accepted testers", () => {
    assert.equal(shouldSendInvite({ group: { isInternalGroup: true }, tester: { state: "NOT_INVITED" } }), false);
    assert.equal(shouldSendInvite({ group: { isInternalGroup: false }, tester: { state: "ACCEPTED" } }), false);
    assert.equal(shouldSendInvite({ group: { isInternalGroup: false }, tester: { state: "INVITED" } }), true);
    assert.equal(shouldSendInvite({ group: { isInternalGroup: false }, tester: null }), true);
  });

  it("builds the required JSON summary fields", () => {
    assert.deepEqual(buildSummary({
      ok: true,
      action: "add-tester",
      dryRun: false,
      email: "a@b.co",
      testerId: "t1",
      groupId: "g1",
      groupName: "External",
      isInternalGroup: false,
      status: "created",
    }), {
      ok: true,
      action: "add-tester",
      dryRun: false,
      email: "a@b.co",
      testerId: "t1",
      groupId: "g1",
      groupName: "External",
      isInternalGroup: false,
      status: "created",
    });
  });
});
