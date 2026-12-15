# Migrations (06–09 applied live; see each file)

Written from the live-database audit. Nothing here has been run. Apply one at a
time, in order, and check the dashboard after each.

| File | Fixes | Risk |
|------|-------|------|
| 01_lock_down_functions.sql | Maintenance + admin functions callable by anyone with the public key | Low. pg_cron runs as `postgres` and is unaffected. |
| 02_hourly_ledger_chain.sql (applied, incl. 02b `gap_tons`) | Tonnage lost across outages; `snapshot_hourly` and `repair_hourly_chain` disagreeing; silent totalizer resets | Medium. Rewrites `tons` on existing rows when `repair_hourly_chain()` is run — back up `hourly` first. |
| 03_remote_firmware.sql | Remote firmware + config tables for the ESP32 boxes | Low (additive). DRAFT — apply after the signing key exists. |
| 04_alerts.sql | Server-side alerts every 5 min (silent scale/gateway, totalizer reset, stale open truck, silent site) | Low (additive). APPLIED. |
| 05_transactions_extra.sql | Site-defined ticket fields (Rietcoal Stockpile Nr / Grade) never reached the cloud or reports | Low (additive, nullable). APPLIED 2026-10-13. |
| 06_ticket_integrity.sql | Tickets lost at MMS (two PCs, one ticket number): rejected uploads dropped by the app, finished tickets overwritten or flipped back to open. Adds `transactions_history`, `ticket_conflicts`, guard trigger, gap/conflict alerts, no hard delete. See `docs/TICKET-LOSS-ANALYSIS.md` | Medium — a trigger on every ticket upload. Fails open; tested on a local copy of the schema. **APPLIED 2026-11-15.** Rollback block at the end of the file. |
| 07_housekeeping_access.sql | Identical re-uploads no longer rewrite rows (Hillside re-sends ~4 000 tickets every 30 s); duplicate indexes and read policy dropped; backup tables moved to schema `archive`; public-key ticket inserts limited to `hillside`; legacy `scale_data` closed; alerts evaluated once per run; `iss_order_tons()` | Low–medium. **APPLIED 2026-11-15** (with 06b: DELETE re-granted to anon — see note in 06). |
| 08_alert_delivery.sql + `supabase/functions/alert-notify` | Alerts by e-mail: `alert_recipients`, `alerts.notified_at`, 5-minute job calling the Edge Function | Low (additive). **APPLIED 2026-11-15.** Sends nothing until the `RESEND_API_KEY` secret is set — see `docs/ALERT-EMAIL-SETUP.md`. |

## Deliberately NOT drafted yet

* **Closing anon INSERT on `readings`, and on `transactions` for Hillside (audit #5).** 07 limits public-key ticket inserts to `hillside`; the rest is still open. Hillside's
  Cloud Sync (`iss-cloud-sync`, `electron/uploader.js`) still posts with the
  public key. Dropping the policy today would stop Hillside uploading. It needs
  an ingest endpoint with a per-site secret and a Cloud Sync update first.
* **Gateway rows in `scales` (#2)** and **site-name normalisation (#13)** —
  need a decision on the canonical site codes (`hillside` vs `Hillside`, `vjs`
  vs `Jvs`).
* **`sites` config table (#5 structure)** — needs the shift times per site.

## Hillside Cloud Sync must keep working

Hillside's Cloud Sync posts with the public (anon) key: `POST transactions?on_conflict=ext_id`
(merge-duplicates). Nothing in this folder touches that path:

* No migration changes the anon INSERT policy. 06 revokes only DELETE and TRUNCATE on `transactions` from the public key — Cloud Sync deletes stale on-site rows with the service key, which is unaffected.
* 06 holds a Hillside upload only when a *different truck* arrives under a ticket number that is already finished; the upload still returns success.
* 01 revokes EXECUTE on maintenance/admin functions only. Trigger functions
  (`register_scale`, `iss_tx_*`) keep firing — Postgres does not check EXECUTE when a trigger fires.
* **Do not drop the anon policies** until a replacement ingest path is live *and* the
  Hillside PC has been updated and confirmed uploading.

Verify after applying 01: a Hillside ticket completed afterwards still appears in
`transactions` (latest `ext_id` like `hillside:%`).
