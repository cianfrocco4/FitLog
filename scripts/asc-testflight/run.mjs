#!/usr/bin/env node
/**
 * List TestFlight beta groups or add a tester by email.
 *
 * Reuses JWT signing and the ASC HTTP client from scripts/asc/.
 *
 *   ASC_ACTION=list-groups node scripts/asc-testflight/run.mjs
 *   ASC_ACTION=add-tester ASC_EMAIL=tester@example.com ASC_DRY_RUN=1 node scripts/asc-testflight/run.mjs
 *   ASC_ACTION=add-tester ASC_EMAIL=tester@example.com ASC_GROUP_NAME="External" node scripts/asc-testflight/run.mjs
 *
 * Required env: APP_STORE_CONNECT_ISSUER_ID, APP_STORE_CONNECT_KEY_ID,
 * APP_STORE_CONNECT_PRIVATE_KEY, APP_STORE_CONNECT_APP_ID.
 * The API key role must be App Manager or Admin.
 */

import { ascGetAll, ascRequest, AscApiError } from "../asc/client.mjs";
import { makeAscToken } from "../asc/jwt.mjs";
import {
  addTesterToGroupPayload,
  buildSummary,
  createTesterPayload,
  findTesterByEmail,
  formatAddTesterPlan,
  formatBetaGroups,
  invitationPayload,
  testerBelongsToApp,
  isAlreadyInGroupError,
  isAlreadyInvitedError,
  isExistingTesterError,
  normalizeBetaGroups,
  normalizeBetaTester,
  planAddTester,
  readOptions,
  selectBetaGroup,
  shouldSendInvite,
  testerGroupMembershipPath,
  testerLookupPaths,
} from "./logic.mjs";

function required(name) {
  const value = process.env[name];
  if (!value || !value.trim()) {
    throw new Error(`Missing required env var: ${name}`);
  }
  return value.trim();
}

function applyArgv(argv) {
  const action = argv[2];
  if (action && !action.startsWith("-") && !process.env.ASC_ACTION) {
    process.env.ASC_ACTION = action;
  }
  if (argv.includes("--dry-run")) {
    process.env.ASC_DRY_RUN = "1";
  }
}

function explainFailure(err) {
  const message = err?.message || String(err);
  if (err instanceof AscApiError && err.status === 401) {
    return `${message}\nThe issuer id, key id, or private key was rejected. Confirm the .p8 matches APP_STORE_CONNECT_KEY_ID.`;
  }
  if (err instanceof AscApiError && err.status === 403) {
    return `${message}\nThe API key role must be App Manager or Admin, and the key must be allowed to access this app.`;
  }
  return message;
}

function printResult(result) {
  console.log(JSON.stringify(result, null, 2));
}

async function loadCredentials() {
  const issuerId = required("APP_STORE_CONNECT_ISSUER_ID");
  const keyId = required("APP_STORE_CONNECT_KEY_ID");
  const privateKey = required("APP_STORE_CONNECT_PRIVATE_KEY");
  const appId = required("APP_STORE_CONNECT_APP_ID");
  const token = makeAscToken({ issuerId, keyId, privateKeyPem: privateKey });
  return { appId, token };
}

async function fetchBetaGroups(token, appId) {
  const page = await ascGetAll(
    token,
    `/v1/apps/${encodeURIComponent(appId)}/betaGroups?limit=200`,
    { maxPages: 5 }
  );
  if (page.truncated) {
    console.log("WARN: beta group list was truncated.");
  }
  return normalizeBetaGroups(page.data);
}

async function fetchTesterCount(token, groupId) {
  const first = await ascRequest(
    token,
    `/v1/betaGroups/${encodeURIComponent(groupId)}/betaTesters?limit=1`
  );
  const total = first?.meta?.paging?.total;
  if (typeof total === "number") return total;
  const page = await ascGetAll(
    token,
    `/v1/betaGroups/${encodeURIComponent(groupId)}/betaTesters?limit=200`,
    { maxPages: 10 }
  );
  return page.data.length;
}

async function attachTesterCounts(token, groups) {
  const counted = [];
  for (const group of groups) {
    try {
      const testerCount = await fetchTesterCount(token, group.id);
      counted.push({ ...group, testerCount });
    } catch (err) {
      console.log(`WARN: could not count testers for group ${group.id}: ${err.message || err}`);
      counted.push({ ...group, testerCount: null });
    }
  }
  return counted;
}

async function fetchTesterGroups(token, testerId) {
  const page = await ascGetAll(
    token,
    `/v1/betaTesters/${encodeURIComponent(testerId)}/betaGroups?limit=200`,
    { maxPages: 5 }
  );
  return {
    ids: page.data.map((item) => item.id).filter(Boolean),
    truncated: Boolean(page.truncated),
  };
}

async function testerIsInGroup(token, groupId, tester) {
  const result = await confirmTesterMembership(token, groupId, tester);
  return result.inGroup;
}

async function confirmTesterMembership(token, groupId, tester) {
  if (tester?.groupIds?.includes(groupId)) return { inGroup: true, checked: true };
  if (!tester?.id || !groupId) return { inGroup: false, checked: false };

  let checked = false;
  try {
    const groups = await fetchTesterGroups(token, tester.id);
    if (groups.ids.includes(groupId)) return { inGroup: true, checked: true };
    if (groups.truncated) {
      console.log(`WARN: beta group list for tester ${tester.id} was truncated.`);
    } else {
      return { inGroup: false, checked: true };
    }
  } catch (err) {
    console.log(`WARN: could not read groups for tester ${tester.id}: ${err.message || err}`);
  }

  if (tester.email) {
    try {
      const page = await ascGetAll(token, testerGroupMembershipPath(tester.email, groupId), { maxPages: 2 });
      return {
        inGroup: page.data.some((item) => item.id === tester.id),
        checked: true,
      };
    } catch (err) {
      console.log(`WARN: could not confirm group membership by email for tester ${tester.id}: ${err.message || err}`);
    }
  }

  try {
    const page = await ascGetAll(
      token,
      `/v1/betaGroups/${encodeURIComponent(groupId)}/betaTesters?limit=200`,
      { maxPages: 50 }
    );
    if (page.data.some((item) => item.id === tester.id)) {
      return { inGroup: true, checked: true };
    }
    if (page.truncated) {
      console.log(`WARN: tester list for group ${groupId} was truncated; membership is unconfirmed.`);
      return { inGroup: false, checked: false };
    }
    return { inGroup: false, checked: true };
  } catch (err) {
    console.log(`WARN: could not list testers for group ${groupId}: ${err.message || err}`);
    return { inGroup: false, checked };
  }
}

async function hydrateTester(token, tester) {
  try {
    const groups = await fetchTesterGroups(token, tester.id);
    tester.groupIds = groups.ids;
  } catch (err) {
    console.log(`WARN: could not read groups for tester ${tester.id}: ${err.message || err}`);
  }
  return tester;
}

async function testerApps(token, testerId) {
  const page = await ascGetAll(
    token,
    `/v1/betaTesters/${encodeURIComponent(testerId)}/apps?limit=50`,
    { maxPages: 2 }
  );
  return page.data.map((item) => item.id).filter(Boolean);
}

async function lookupTester(token, appId, email) {
  const paths = testerLookupPaths(email, appId);
  let lastError = null;
  for (let i = 0; i < paths.length; i += 1) {
    try {
      const page = await ascGetAll(token, paths[i], { maxPages: 2 });
      const testers = page.data.map(normalizeBetaTester);
      if (i === 0) {
        const match = findTesterByEmail(testers, email);
        if (match) return hydrateTester(token, match);
        console.log("App-scoped tester lookup found no match; retrying by email only.");
        continue;
      }

      const emailMatches = testers.filter(
        (tester) => tester.email && tester.email.trim().toLowerCase() === email.trim().toLowerCase()
      );
      for (const candidate of emailMatches) {
        if (!testerBelongsToApp(candidate, appId)) {
          try {
            candidate.appIds = await testerApps(token, candidate.id);
          } catch (err) {
            console.log(`WARN: could not read apps for tester ${candidate.id}: ${err.message || err}`);
          }
        }
        if (testerBelongsToApp(candidate, appId)) {
          return hydrateTester(token, candidate);
        }
      }
      if (emailMatches.length > 0) {
        console.log(`Email ${email} matched tester records for other apps; treating as missing for app ${appId}.`);
      }
      return null;
    } catch (err) {
      lastError = err;
      const canFallback = err instanceof AscApiError && err.status === 400 && i === 0;
      if (!canFallback) throw err;
      console.log("WARN: filter[apps] was rejected; retrying tester lookup by email only.");
    }
  }
  if (lastError) throw lastError;
  return null;
}

async function readTester(token, testerId) {
  const body = await ascRequest(token, `/v1/betaTesters/${encodeURIComponent(testerId)}`);
  const tester = normalizeBetaTester(body?.data);
  try {
    const groups = await fetchTesterGroups(token, testerId);
    tester.groupIds = groups.ids;
  } catch (err) {
    console.log(`WARN: could not read groups for tester ${testerId}: ${err.message || err}`);
  }
  return tester;
}

async function addExistingTesterToGroup(token, groupId, testerId) {
  try {
    await ascRequest(
      token,
      `/v1/betaGroups/${encodeURIComponent(groupId)}/relationships/betaTesters`,
      { method: "POST", body: addTesterToGroupPayload(testerId) }
    );
    console.log(`added tester ${testerId} to beta group ${groupId}`);
    return "added";
  } catch (err) {
    const current = await readTester(token, testerId).catch(() => ({ id: testerId, groupIds: [] }));
    const membership = await confirmTesterMembership(token, groupId, current);
    if (membership.inGroup) {
      console.log(`tester ${testerId} is already in beta group ${groupId}; continuing`);
      return "already-in-group";
    }
    if (!membership.checked && isAlreadyInGroupError(err)) {
      console.log(`tester ${testerId} assignment reported an existing membership; continuing`);
      return "already-in-group";
    }
    throw err;
  }
}

async function sendInviteIfNeeded(token, appId, tester, group) {
  if (!shouldSendInvite({ group, tester })) {
    if (group.isInternalGroup) {
      console.log(`skipping invitation for internal group ${group.id}`);
    } else {
      console.log(`tester ${tester.id} is already ${tester.state || "accepted"}; skipping invitation`);
    }
    return { sent: false, skipped: true };
  }
  try {
    await ascRequest(token, "/v1/betaTesterInvitations", {
      method: "POST",
      body: invitationPayload({ appId, testerId: tester.id }),
    });
    console.log(`sent TestFlight invitation to tester ${tester.id}`);
    return { sent: true, skipped: false };
  } catch (err) {
    if (isAlreadyInvitedError(err)) {
      console.log(`invitation for tester ${tester.id} already sent or accepted: ${err.message}`);
      return { sent: false, skipped: true };
    }
    throw err;
  }
}

async function commandListGroups(token, appId, options) {
  const groups = await attachTesterCounts(token, await fetchBetaGroups(token, appId));
  console.log(formatBetaGroups(groups));
  printResult(buildSummary({
    ok: true,
    action: "list-groups",
    dryRun: options.dryRun,
    email: null,
    testerId: null,
    groupId: null,
    groupName: null,
    isInternalGroup: null,
    status: "listed",
    groups: groups.map((group) => ({
      id: group.id,
      name: group.name,
      isInternalGroup: group.isInternalGroup,
      testerCount: group.testerCount,
    })),
  }));
}

async function commandAddTester(token, appId, options) {
  let groups = await fetchBetaGroups(token, appId);
  if (!options.groupName) {
    groups = await attachTesterCounts(token, groups);
  }
  console.log(formatBetaGroups(groups));

  const selected = selectBetaGroup(groups, options.groupName);
  if (!selected.ok) {
    throw new Error(selected.reason);
  }

  const tester = await lookupTester(token, appId, options.email);
  if (tester && !(tester.groupIds || []).includes(selected.group.id)) {
    if (await testerIsInGroup(token, selected.group.id, tester)) {
      tester.groupIds = [...(tester.groupIds || []), selected.group.id];
    }
  }
  const planned = planAddTester({
    groups,
    groupName: options.groupName,
    email: options.email,
    firstName: options.firstName,
    lastName: options.lastName,
    tester,
    dryRun: options.dryRun,
  });
  if (!planned.ok) {
    throw new Error(planned.errors.join(" "));
  }

  console.log(formatAddTesterPlan(planned.plan));

  if (options.dryRun) {
    printResult(buildSummary({
      ok: true,
      action: "add-tester",
      dryRun: true,
      email: options.email,
      testerId: planned.plan.testerId,
      groupId: planned.plan.groupId,
      groupName: planned.plan.groupName,
      isInternalGroup: planned.plan.isInternalGroup,
      status: "planned",
    }));
    return;
  }

  let testerId = tester?.id || null;
  let status = planned.plan.status;
  let current = tester;

  if (!testerId) {
    try {
      const created = await ascRequest(token, "/v1/betaTesters", {
        method: "POST",
        body: createTesterPayload({
          email: options.email,
          firstName: options.firstName,
          lastName: options.lastName,
          groupId: planned.plan.groupId,
        }),
      });
      testerId = created?.data?.id;
      if (!testerId) throw new Error("App Store Connect did not return a beta tester id.");
      console.log(`created tester ${options.email} (${testerId}) in group ${planned.plan.groupId}`);
      current = await readTester(token, testerId);
      status = "created";
    } catch (err) {
      if (!isExistingTesterError(err) && !(err instanceof AscApiError && err.status === 409)) {
        throw err;
      }
      const existing = await lookupTester(token, appId, options.email);
      if (!existing?.id) throw err;
      console.log(`tester ${options.email} already exists (${existing.id}); assigning to the selected group`);
      testerId = existing.id;
      current = existing;
      if (await testerIsInGroup(token, planned.plan.groupId, existing)) {
        status = "already-in-group";
      } else {
        status = await addExistingTesterToGroup(token, planned.plan.groupId, testerId);
        current = await readTester(token, testerId);
      }
    }
  } else if (!planned.plan.alreadyInGroup) {
    status = await addExistingTesterToGroup(token, planned.plan.groupId, testerId);
    current = await readTester(token, testerId);
  } else {
    console.log(`tester ${testerId} is already in beta group ${planned.plan.groupId}`);
    status = "already-in-group";
    current = tester;
  }

  const invite = await sendInviteIfNeeded(token, appId, current, selected.group);
  if (invite.sent && status === "already-in-group") {
    status = "invited";
  }

  printResult(buildSummary({
    ok: true,
    action: "add-tester",
    dryRun: false,
    email: options.email,
    testerId,
    groupId: planned.plan.groupId,
    groupName: planned.plan.groupName,
    isInternalGroup: planned.plan.isInternalGroup,
    status,
  }));
}

async function main() {
  applyArgv(process.argv);
  const options = readOptions(process.env);
  const { appId, token } = await loadCredentials();
  if (options.action === "list-groups") {
    await commandListGroups(token, appId, options);
    return;
  }
  await commandAddTester(token, appId, options);
}

main().catch((err) => {
  console.error(explainFailure(err));
  if (err?.stack && process.env.ASC_DEBUG === "1") console.error(err.stack);
  process.exit(1);
});
