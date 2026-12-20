/**
 * Pure planning for TestFlight beta-group listing and tester invites.
 * No network and no secrets. scripts/asc-testflight/run.mjs performs the writes.
 */

const ACTIONS = new Set(["list-groups", "add-tester"]);
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const EMAIL_MAX = 254;
const NAME_MAX = 100;

/** null = unset, true = dry run, false = perform writes. Anything else throws. */
export function parseDryRun(value) {
  if (value == null || String(value).trim() === "") return null;
  const text = String(value).trim().toLowerCase();
  if (text === "1" || text === "true" || text === "yes") return true;
  if (text === "0" || text === "false" || text === "no") return false;
  throw new Error(`ASC_DRY_RUN must be 1 or 0 (got ${JSON.stringify(String(value))}).`);
}

function blankToNull(value) {
  const text = String(value ?? "").trim();
  return text ? text : null;
}

export function normalizeEmail(value) {
  return String(value ?? "").trim();
}

export function validateEmail(value) {
  const email = normalizeEmail(value);
  if (!email) {
    return { ok: false, email: "", error: "email is required when action=add-tester." };
  }
  if (email.length > EMAIL_MAX) {
    return {
      ok: false,
      email,
      error: `email is ${email.length} characters (limit is ${EMAIL_MAX}).`,
    };
  }
  if (!EMAIL_RE.test(email)) {
    return { ok: false, email, error: `email ${JSON.stringify(email)} is not a valid address.` };
  }
  return { ok: true, email, error: null };
}

export function normalizeOptionalName(value, field) {
  const text = blankToNull(value);
  if (!text) return null;
  if (text.length > NAME_MAX) {
    throw new Error(`${field} is ${text.length} characters (limit is ${NAME_MAX}).`);
  }
  return text;
}

export function readOptions(env = {}) {
  const rawAction = String(env.ASC_ACTION || "list-groups").trim().toLowerCase() || "list-groups";
  if (!ACTIONS.has(rawAction)) {
    throw new Error(
      `Action must be list-groups or add-tester (got ${JSON.stringify(rawAction)}).`
    );
  }
  const dryRunParsed = parseDryRun(env.ASC_DRY_RUN);
  const dryRun = dryRunParsed === true;
  const groupName = blankToNull(env.ASC_GROUP_NAME);
  const firstName = normalizeOptionalName(env.ASC_FIRST_NAME, "first_name");
  const lastName = normalizeOptionalName(env.ASC_LAST_NAME, "last_name");

  let email = null;
  if (rawAction === "add-tester") {
    const checked = validateEmail(env.ASC_EMAIL);
    if (!checked.ok) throw new Error(checked.error);
    email = checked.email;
  } else {
    const maybe = normalizeEmail(env.ASC_EMAIL);
    email = maybe || null;
  }

  return {
    action: rawAction,
    email,
    firstName,
    lastName,
    groupName,
    dryRun,
  };
}

export function normalizeBetaGroup(resource) {
  const attributes = resource?.attributes || {};
  return {
    id: resource?.id || "",
    name: attributes.name || "",
    isInternalGroup: attributes.isInternalGroup === true,
    testerCount: Number.isFinite(resource?.testerCount) ? resource.testerCount : null,
  };
}

export function normalizeBetaGroups(resources = []) {
  return (Array.isArray(resources) ? resources : []).map(normalizeBetaGroup);
}

export function formatBetaGroups(groups = []) {
  const list = Array.isArray(groups) ? groups : [];
  const lines = [`Beta groups (${list.length}):`];
  if (list.length === 0) {
    lines.push("  (none)");
    return lines.join("\n");
  }
  for (const group of list) {
    const count = group.testerCount == null ? "" : ` testerCount=${group.testerCount}`;
    lines.push(
      `  id=${group.id} name=${JSON.stringify(group.name || "")} isInternalGroup=${group.isInternalGroup === true}${count}`
    );
  }
  return lines.join("\n");
}

export function findGroupByName(groups, groupName) {
  const wanted = String(groupName ?? "").trim().toLowerCase();
  if (!wanted) return null;
  const list = Array.isArray(groups) ? groups : [];
  return list.find((group) => String(group.name || "").trim().toLowerCase() === wanted) || null;
}

export function availableGroupNames(groups = []) {
  return (Array.isArray(groups) ? groups : [])
    .map((group) => group.name)
    .filter((name) => String(name || "").trim())
    .join(", ") || "(none)";
}

/**
 * Default group when group_name is omitted:
 * 1. External group with the most testers (ties keep the first discovered).
 * 2. Else the first non-internal group.
 * 3. Else the first internal group.
 */
export function selectDefaultBetaGroup(groups = []) {
  const list = Array.isArray(groups) ? groups : [];
  if (list.length === 0) {
    return { ok: false, group: null, reason: "No TestFlight beta groups were returned for this app." };
  }
  const external = list.filter((group) => group.isInternalGroup !== true);
  if (external.length > 0) {
    const allCounted = external.every((group) => Number.isFinite(group.testerCount));
    if (allCounted) {
      let best = external[0];
      for (const group of external.slice(1)) {
        if (group.testerCount > best.testerCount) best = group;
      }
      return { ok: true, group: best, reason: null, rule: "external-most-testers" };
    }
    return { ok: true, group: external[0], reason: null, rule: "first-external" };
  }
  const internal = list.find((group) => group.isInternalGroup === true) || list[0];
  return { ok: true, group: internal, reason: null, rule: "first-internal" };
}

export function selectBetaGroup(groups, groupName) {
  const list = Array.isArray(groups) ? groups : [];
  const wanted = blankToNull(groupName);
  if (wanted) {
    const match = findGroupByName(list, wanted);
    if (!match) {
      return {
        ok: false,
        group: null,
        reason: `No beta group named ${JSON.stringify(wanted)} (available: ${availableGroupNames(list)}).`,
      };
    }
    return { ok: true, group: match, reason: null, rule: "explicit-name" };
  }
  return selectDefaultBetaGroup(list);
}

export function normalizeBetaTester(resource) {
  const attributes = resource?.attributes || {};
  const groupIds = (resource?.relationships?.betaGroups?.data || [])
    .map((item) => item?.id)
    .filter(Boolean);
  const appIds = (resource?.relationships?.apps?.data || [])
    .map((item) => item?.id)
    .filter(Boolean);
  return {
    id: resource?.id || "",
    email: attributes.email || "",
    firstName: attributes.firstName || "",
    lastName: attributes.lastName || "",
    inviteType: attributes.inviteType || "",
    state: attributes.state || "",
    groupIds,
    appIds,
  };
}

export function testerBelongsToApp(tester, appId) {
  const wanted = String(appId || "").trim();
  if (!wanted) return false;
  return (tester?.appIds || []).includes(wanted);
}

export function findTesterByEmail(testers, email, { appId = null } = {}) {
  const wanted = normalizeEmail(email).toLowerCase();
  if (!wanted) return null;
  const list = Array.isArray(testers) ? testers : [];
  const matches = list.filter((tester) => normalizeEmail(tester.email).toLowerCase() === wanted);
  if (!appId) return matches[0] || null;
  return matches.find((tester) => testerBelongsToApp(tester, appId)) || null;
}

export function testerLookupPaths(email, appId) {
  const encodedEmail = encodeURIComponent(normalizeEmail(email));
  const encodedApp = encodeURIComponent(String(appId || "").trim());
  return [
    `/v1/betaTesters?filter[email]=${encodedEmail}&filter[apps]=${encodedApp}&limit=50`,
    `/v1/betaTesters?filter[email]=${encodedEmail}&include=apps&limit=50`,
  ];
}

export function testerGroupMembershipPath(email, groupId) {
  const encodedEmail = encodeURIComponent(normalizeEmail(email));
  const encodedGroup = encodeURIComponent(String(groupId || "").trim());
  return `/v1/betaTesters?filter[email]=${encodedEmail}&filter[betaGroups]=${encodedGroup}&limit=50`;
}

export function createTesterPayload({ email, firstName, lastName, groupId }) {
  const attributes = { email };
  if (firstName) attributes.firstName = firstName;
  if (lastName) attributes.lastName = lastName;
  return {
    data: {
      type: "betaTesters",
      attributes,
      relationships: {
        betaGroups: {
          data: [{ type: "betaGroups", id: groupId }],
        },
      },
    },
  };
}

export function addTesterToGroupPayload(testerId) {
  return {
    data: [{ type: "betaTesters", id: testerId }],
  };
}

export function invitationPayload({ appId, testerId }) {
  return {
    data: {
      type: "betaTesterInvitations",
      relationships: {
        app: { data: { type: "apps", id: appId } },
        betaTester: { data: { type: "betaTesters", id: testerId } },
      },
    },
  };
}

/** Apple error details only. Never include the request path, which can contain invit/exists. */
export function errorDetailText(err) {
  if (!err) return "";
  if (typeof err === "string") return err;
  const errors = err.body?.errors;
  if (Array.isArray(errors) && errors.length > 0) {
    return errors
      .map((item) => [item?.code, item?.title, item?.detail].filter(Boolean).join(" "))
      .filter(Boolean)
      .join(" ");
  }
  const message = String(err.message || "");
  const prefixed = message.match(/^ASC \d+ \S+ \S+:\s*(.*)$/);
  return prefixed ? prefixed[1] : message;
}

function isClientConflict(err) {
  const status = err?.status;
  return status === 409 || status === 400 || status === 422;
}

export function isAlreadyInGroupError(err) {
  if (!isClientConflict(err)) return false;
  const text = errorDetailText(err);
  if (/\b(does not exist|not associated|not a member|not found|cannot find)\b/i.test(text)) {
    return false;
  }
  return /\balready (associated|a member|in (the |this )?group)\b|\bduplicate\b/i.test(text);
}

export function isAlreadyInvitedError(err) {
  if (!isClientConflict(err)) return false;
  const text = errorDetailText(err);
  if (/\b(not invited|cannot invite|unable to invite|invalid invitation)\b/i.test(text)) {
    return false;
  }
  return /\balready.{0,40}(invited|accepted)\b|\b(invited|accepted).{0,40}already\b/i.test(text);
}

export function isExistingTesterError(err) {
  if (!isClientConflict(err)) return false;
  const text = errorDetailText(err);
  if (/\b(does not exist|not found)\b/i.test(text)) return false;
  return /\balready exists\b|\bduplicate\b|\bemail.{0,40}(taken|in use|already)\b/i.test(text);
}

export function testerAlreadyInGroup(tester, groupId) {
  if (!tester || !groupId) return false;
  return (tester.groupIds || []).includes(groupId);
}

export function shouldSendInvite({ group, tester } = {}) {
  if (group?.isInternalGroup === true) return false;
  const state = String(tester?.state || "").toUpperCase();
  if (state === "ACCEPTED" || state === "INSTALLED") return false;
  return true;
}

export function planAddTester({
  groups,
  groupName = null,
  email,
  firstName = null,
  lastName = null,
  tester = null,
  dryRun = false,
} = {}) {
  const selected = selectBetaGroup(groups, groupName);
  if (!selected.ok) {
    return { ok: false, errors: [selected.reason], plan: null };
  }
  const group = selected.group;
  const exists = Boolean(tester?.id);
  const alreadyInGroup = exists && testerAlreadyInGroup(tester, group.id);
  const intendedMutations = [];

  if (!exists) {
    intendedMutations.push({
      method: "POST",
      path: "/v1/betaTesters",
      purpose: `Create tester ${email} and assign to ${group.name || group.id}`,
      payload: createTesterPayload({
        email,
        firstName,
        lastName,
        groupId: group.id,
      }),
    });
  } else if (!alreadyInGroup) {
    intendedMutations.push({
      method: "POST",
      path: `/v1/betaGroups/${group.id}/relationships/betaTesters`,
      purpose: `Add existing tester ${tester.id} to ${group.name || group.id}`,
      payload: addTesterToGroupPayload(tester.id),
    });
  }

  const inviteNeeded = shouldSendInvite({ group, tester: exists ? tester : null });
  if (inviteNeeded) {
    intendedMutations.push({
      method: "POST",
      path: "/v1/betaTesterInvitations",
      purpose: exists
        ? `Resend or confirm the TestFlight invite for ${email}`
        : `Send the TestFlight invite for ${email} if Apple did not already invite them`,
    });
  }

  let status = "planned";
  if (!dryRun) {
    if (!exists) status = "created";
    else if (alreadyInGroup) status = "already-in-group";
    else status = "added";
  }

  return {
    ok: true,
    errors: [],
    plan: {
      action: "add-tester",
      dryRun: Boolean(dryRun),
      email,
      firstName,
      lastName,
      testerExists: exists,
      testerId: tester?.id || null,
      testerState: tester?.state || null,
      alreadyInGroup,
      groupId: group.id,
      groupName: group.name,
      isInternalGroup: group.isInternalGroup === true,
      selectionRule: selected.rule,
      inviteNeeded,
      intendedMutations,
      status,
    },
  };
}

export function formatAddTesterPlan(plan) {
  const lines = [
    `Selected group: id=${plan.groupId} name=${JSON.stringify(plan.groupName || "")} isInternalGroup=${plan.isInternalGroup} rule=${plan.selectionRule}`,
    `Tester exists: ${plan.testerExists ? "yes" : "no"}${plan.testerId ? ` id=${plan.testerId}` : ""}${plan.testerState ? ` state=${plan.testerState}` : ""}`,
    `Already in group: ${plan.alreadyInGroup ? "yes" : "no"}`,
    "Intended API mutations:",
  ];
  if (plan.intendedMutations.length === 0) {
    lines.push("  (none)");
  } else {
    for (const mutation of plan.intendedMutations) {
      lines.push(`  ${mutation.method} ${mutation.path} — ${mutation.purpose}`);
    }
  }
  return lines.join("\n");
}

export function buildSummary({
  ok = true,
  action,
  dryRun = false,
  email = null,
  testerId = null,
  groupId = null,
  groupName = null,
  isInternalGroup = null,
  status = null,
  groups = undefined,
} = {}) {
  const summary = {
    ok: Boolean(ok),
    action,
    dryRun: Boolean(dryRun),
    email,
    testerId,
    groupId,
    groupName,
    isInternalGroup,
    status,
  };
  if (groups !== undefined) summary.groups = groups;
  return summary;
}
