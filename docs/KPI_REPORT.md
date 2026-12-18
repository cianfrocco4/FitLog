# KPI report (App Store Connect + RevenueCat)

Weekly numbers for Workout Log AI conversion, retention, and App Store performance. The job writes a JSON contract for WL - Finance and a Markdown summary for the weekly brief.

`null` means the source, secret, or permission was missing. It is not zero. The only intentional zero is `paid_acquisition_spend`, which is the no-paid-spend guardrail.

Nothing in this workflow is committed from the API. Keys stay in GitHub Actions secrets.

## Secrets

Repo → **Settings → Secrets and variables → Actions**.

### Reused App Store Connect secrets

Same names as [ASC review intake](ASC_REVIEW_INTAKE.md) and [ASC release](ASC_RELEASE.md):

| Secret | Required | Purpose |
| --- | --- | --- |
| `APP_STORE_CONNECT_ISSUER_ID` | Live run | JWT `iss` |
| `APP_STORE_CONNECT_KEY_ID` | Live run | JWT `kid` |
| `APP_STORE_CONNECT_PRIVATE_KEY` | Live run | `.p8` PEM or key body. Literal `\n` is accepted. |
| `APP_STORE_CONNECT_APP_ID` | Live run | Numeric Apple ID of Workout Log AI |

A live run fails if any of those four are missing. A dry run does not.

### Optional App Store Connect secret

| Secret | Purpose |
| --- | --- |
| `APP_STORE_CONNECT_VENDOR_NUMBER` | Vendor number from Payments and Financial Reports. Required only for `GET /v1/salesReports`. |

Without it, sales proceeds, sales-report refunds, and lifetime SKU units stay `null` unless RevenueCat returned them. The rest of the job still succeeds.

Analytics Reports (impressions, product page views, first-time downloads) need a key that can call `GET /v1/apps/{id}/analyticsReportRequests`. Admin or Sales and Reports can. An App Manager key often gets **403**. That 403 is recorded in `missing_sources` and does not fail the job. If no ONGOING request exists and the key is allowed to create one, the live job creates an `ONGOING` request so the next week can download instances. The first run after that create is still `null` for those metrics, because Apple needs a day or two to generate files.

### RevenueCat secrets (not in the repo today)

Add both before subscription KPIs can be non-null:

| Secret | Value |
| --- | --- |
| `REVENUECAT_API_KEY` | Secret API key (`sk_…`) from RevenueCat → Project settings → API keys. It needs `charts_metrics:overview:read` and `charts_metrics:charts:read`. |
| `REVENUECAT_PROJECT_ID` | Project id (`proj…`) from the project URL or `GET /v2/projects`. |

Do **not** put the public SDK key (`appl_…` in `FitLog/Info.plist`) in `REVENUECAT_API_KEY`. The report treats an `appl_` value as misconfigured and does not send it.

If either secret is missing, or the key is an `appl_` key, RevenueCat status is `missing_secrets` or `misconfigured`. The job still publishes App Store Connect KPIs. The Markdown summary and `missing_sources` name the exact variable to add.

## How to run

Actions → **KPI report** → **Run workflow**.

| Input | Default | Meaning |
| --- | --- | --- |
| `dry_run` | false | Build the schema without calling Apple or RevenueCat. |
| `lookback_days` | `7` | Integer from 1 to 31. |
| `post_issue` | true | Comment on the standing issue **Workout Log AI KPI report**. Skipped when `dry_run` is true. |

The schedule is Friday 12:00 UTC (07:00 EST / 08:00 EDT).

A lookback of 7 is seven settled dates, not including yesterday. Daily sales for a Pacific date are published the next day by 8 a.m. Pacific. App Store Downloads are final two days after the event date. Discovery and Engagement (impressions and product page views) is final three days after the event date, so that report uses a window of the same length ending one day earlier. A report that still contains an unfinished day stays null rather than publishing a shorter sum as the full window. `as_of_utc` is still when the job ran. A sales `404` whose detail says there were no sales is a real zero for that day. Any other missing day leaves the sales totals `null`.

The job summary is the Markdown report. The `kpi-report` artifact contains `kpi-report.json` and `kpi-report.md` (kept 90 days). Scheduled runs and manual runs with `post_issue` comment on one open issue with that title. They do not open a new issue every week.

Local dry run, no keys:

```bash
node scripts/kpi-report/run.mjs --dry-run --lookback-days 7 --out-dir kpi-reports
```

`kpi-reports/` is gitignored.

Tests:

```bash
node --test scripts/kpi-report/*.test.mjs
```

The workflow runs those tests on pull requests that touch this script, `scripts/asc/`, or this workflow. It does not change `ios-ci.yml`.

## JSON contract

`schema_version` is `1`. The finance object is `finance`. The same `missing_sources` array is also at the top of the file. `field_sources` is `revenuecat`, `app_store_connect`, `derived`, `guardrail`, `missing`, or `report`. `field_notes` says how each value was chosen.

Plan maps always use these product ids (from `Configuration.storekit` and `RevenueCatConfig.swift`):

| Product id | Price |
| --- | --- |
| `workoutlogai_premium_monthly` | $5.99 / month |
| `workoutlogai_premium_annual` | $49.99 / year |
| `workoutlogai_premium_lifetime` | $99.99 once |

A missing product segment is `null` inside the map, not `0`. Lifetime renewal is always `null` because that product does not renew. That null is not a missing secret.

Rates are ratios from 0 to 1. `net_mrr` is `gross_mrr × 0.85` (Apple Small Business Program, 15% fee) and is `null` when `gross_mrr` is `null`.

## Where each finance field comes from

| Field | Populated from | Null until |
| --- | --- | --- |
| `gross_mrr` | RevenueCat v2 chart `mrr` latest, else overview metric `mrr` | `REVENUECAT_API_KEY` / `REVENUECAT_PROJECT_ID` missing, `appl_` key, or the call failed |
| `net_mrr` | Derived: `gross_mrr × 0.85` | `gross_mrr` is null |
| `arr` | RevenueCat v2 chart `arr` latest, else overview `arr`, else derived `gross_mrr × 12` | No MRR and no ARR payload |
| `period_gross_revenue` | RevenueCat v2 `GET /v2/projects/{id}/metrics/revenue?revenue_type=revenue` for the lookback window | That call failed or RevenueCat is not configured. The 28-day overview revenue number is not substituted |
| `period_net_proceeds` | RevenueCat v2 `revenue_type=proceeds`, else ASC sales `Units × Developer Proceeds` when every day in the window downloaded and every money row is USD | Both unavailable, the window is missing a day, or proceeds are not all USD. Sales needs `APP_STORE_CONNECT_VENDOR_NUMBER` |
| `refund_count` | RevenueCat v2 chart `refunds` transaction-count series, else negative Units on a complete ASC sales window | Chart series is unlabeled (not guessed) or the sales window is incomplete |
| `refund_amount` | RevenueCat v2 chart `refunds` revenue series, else the absolute value of `Units × Developer Proceeds` on refund rows, USD only | Unlabeled, non-USD, or an incomplete sales window |
| `active_subscribers_by_plan` | RevenueCat v2 chart `actives`, segmented by product id. Lifetime can also come from `non-subscription_purchases` | No product segment. An absent product stays null |
| `new_paid_by_plan` | RevenueCat v2 chart `actives_new` totals in the window, by product id. Lifetime falls back to `non-subscription_purchases` | No product segment |
| `lifetime_units_sold` | Object `{ period, cumulative }`. `period` is the lifetime product on `non-subscription_purchases`, else an ASC sales row whose SKU is `workoutlogai_premium_lifetime`. `cumulative` is null until an all-time source exists | The whole field is null when neither number was observed. An omitted sales row is not zero |
| `first_time_downloads` | ASC Analytics **App Store Downloads Standard**, Download Type = First-time. Rows are filtered by the file's Date column. A later instance replaces an earlier restatement of the same date | Analytics permission, the report is not generated yet, the file has no Date column, or a segment failed to download. A partial download is not published as the total. Sales app units are not copied here |
| `trials_started` | RevenueCat v2 chart `trials_new`, summed over the window | Chart missing or empty. An active-trial snapshot is not used |
| `active_trials` | RevenueCat v2 chart `trials` latest, else overview `active_trials` | RevenueCat unavailable |
| `trial_to_paid_conversions` | RevenueCat v2 chart `trial_conversion` | Chart missing or unlabeled |
| `trial_to_paid_rate` | RevenueCat v2 chart `trial_conversion_rate`, else `trial_to_paid_conversions / trials_started` when trials started is greater than zero | Inputs missing, or trials started is zero (division is not reported as zero) |
| `download_to_trial_rate` | Derived: `trials_started / first_time_downloads` when downloads is greater than zero | Either input is null, or downloads is zero |
| `active_paid_subscriptions` | RevenueCat v2 chart `actives` total, else monthly + annual from that chart (lifetime excluded), else overview | None of those values exist |
| `churned_subscriptions` | RevenueCat v2 chart `churn` count series | The only series is an unlabeled rate |
| `logo_churn_rate` | RevenueCat v2 chart `churn` rate, else `churned / (active paid + churned)` | Counts or the rate are missing |
| `revenue_churn_rate` | RevenueCat v2 chart `mrr_movement` rate, else churned MRR from that chart divided by `gross_mrr` | The movement chart does not label churn, or MRR is null or zero |
| `renewal_rate_by_plan` | RevenueCat v2 `subscription_retention`. Monthly uses Month 1 on `workoutlogai_premium_monthly`. Annual uses Month 12 on `workoutlogai_premium_annual`. Lifetime is always null | Period label or product segment missing |
| `m2_paid_retention` | Same chart, most recent unsegmented or Total cohort, Month 2 | Chart, permission, or Month 2 label missing |
| `m3_paid_retention` | Same chart, Month 3 | Same |
| `m12_annual_renewal_rate` | Month 12 on the annual product segment only. A mixed Month 12 is not used | Annual segment or Month 12 label missing |
| `arppu` | RevenueCat overview `arppu`, else `period_gross_revenue / active_paid_subscriptions` when active paid is greater than zero | Both missing |
| `estimated_ltv` | RevenueCat v2 chart `ltv_per_paying_customer`, else `arppu / logo_churn_rate` when churn rate is greater than zero | Cohort LTV missing and the rough estimate cannot be formed. The derived value is marked in `field_notes` |
| `paid_acquisition_spend` | Guardrail constant `0` | Never null. Not an ads measurement |
| `as_of_utc` | Report clock | Never null |
| `lookback_days` | Workflow input, default 7 | Never null |
| `missing_sources` | One entry per missing secret, permission, or unlabeled response that left a metric null | Empty array when nothing is missing. The array itself is never null |

`missing_sources[]` items are `{ id, kind, detail, fields }`. `kind` is `secret`, `permission`, or `unavailable`.

## Other App Store fields

These sit on `app_store_connect`, outside the finance object:

| Field | Source |
| --- | --- |
| Live version and recent version states | `GET /v1/apps/{id}/appStoreVersions` |
| Recent written reviews | `GET /v1/apps/{id}/customerReviews` |
| Apple's written review summary | `GET /v1/apps/{id}/customerReviewSummarizations?filter[platform]=IOS` when the key can read it |
| Storefront average and rating count | Public iTunes lookup `https://itunes.apple.com/lookup?id={appId}&country=us`. This is not an authenticated ASC ratings endpoint |
| Impressions and product page views | Analytics report App Store Discovery and Engagement (Event = Impression, Event = Page view on a product page) |
| Crashes per 1,000 sessions | Opt-in App Crashes and App Sessions. Not a crash-free-user rate |

A failure of reviews, iTunes lookup, sales, or analytics is stored on `app_store_connect.errors` and in `missing_sources` when a finance field stays null. Only a failed read of the app record (missing secret or 401/403 on `GET /v1/apps/{id}`) fails the job.
