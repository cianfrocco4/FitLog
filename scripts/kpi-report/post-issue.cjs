// GitHub Actions helper (actions/github-script). Finds or creates one standing
// KPI issue and comments with the latest report. Does not open a new issue
// on every run.
"use strict";

const fs = require("fs");
const path = require("path");

const ISSUE_TITLE = "Workout Log AI KPI report";
const ISSUE_INTRO = `Standing report for Workout Log AI conversion, retention, and App Store performance.

Each comment is one run of the **KPI report** workflow (\`.github/workflows/kpi-report.yml\`). The machine-readable contract is the \`kpi-report\` artifact (\`kpi-report.json\`).

\`null\` means the source was missing. It is not zero. \`paid_acquisition_spend\` is the no-paid-spend guardrail and stays \`0\`.

Leave this issue open while the weekly report is active. Full setup: \`docs/KPI_REPORT.md\`.
`;

module.exports = async function postKpiReport({ github, context, core }) {
  const reportPath = path.join(process.cwd(), "kpi-reports", "kpi-report.md");
  if (!fs.existsSync(reportPath)) {
    throw new Error(`Missing ${reportPath}. The KPI script must write it before this step.`);
  }
  const report = fs.readFileSync(reportPath, "utf8").trim();
  if (!report) throw new Error(`${reportPath} is empty.`);

  const { owner, repo } = context.repo;
  const issues = await github.paginate(github.rest.issues.listForRepo, {
    owner,
    repo,
    state: "open",
    per_page: 100,
  });
  let issue = issues.find((item) => item.title === ISSUE_TITLE && !item.pull_request);

  if (!issue) {
    const created = await github.rest.issues.create({
      owner,
      repo,
      title: ISSUE_TITLE,
      body: ISSUE_INTRO,
    });
    issue = created.data;
    core.info(`Created KPI issue #${issue.number}`);
  } else {
    core.info(`Using existing KPI issue #${issue.number}`);
  }

  const runUrl = `${context.serverUrl}/${owner}/${repo}/actions/runs/${context.runId}`;
  let commentBody = `From [KPI report run ${context.runId}](${runUrl}).\n\n${report}\n`;
  const maxLen = 65000;
  if (commentBody.length > maxLen) {
    commentBody =
      commentBody.slice(0, maxLen - 80).trimEnd() +
      "\n\n_Truncated for GitHub comment size. The artifact has the full JSON and Markdown._\n";
  }

  await github.rest.issues.createComment({
    owner,
    repo,
    issue_number: issue.number,
    body: commentBody,
  });

  const issueUrl = issue.html_url || `https://github.com/${owner}/${repo}/issues/${issue.number}`;
  core.notice(`Posted KPI report to ${issueUrl}`);
  await core.summary
    .addHeading("KPI tracking issue", 2)
    .addLink(`Issue #${issue.number}`, issueUrl)
    .addRaw("\n\n`null` in that comment is missing data, not zero.\n")
    .write();
};
