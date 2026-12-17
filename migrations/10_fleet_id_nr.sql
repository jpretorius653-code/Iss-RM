-- 10 — the driver's ID / passport number on the fleet list.
--
-- Applied 2026-12-17. Migrations 06–09 are applied too; their files are on the PR #2 branch
-- (claude/wonderful-sagan-97i0xt) until it is merged.
--
-- Used by the Remote Monitor Fleet page (column, form, template, upload, export) and by the
-- weighbridge app 10.2.5+ (two-way fleet sync). Additive and nullable: existing rows, older
-- weighbridge builds (they never send the column, and PostgREST upserts only the columns sent) and
-- every policy are unaffected. Rows stay site-scoped by the fleet_site_* RLS policies.
alter table public.fleet add column if not exists id_nr text;
comment on column public.fleet.id_nr is 'Driver ID or passport number (personal information - site-scoped by RLS). Set from the weighbridge Fleet tab or the Remote Monitor Fleet page.';
