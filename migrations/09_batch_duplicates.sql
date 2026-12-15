-- 09 — one upload batch carrying the same ticket row twice no longer fails.
--
-- Symptom (MMS, Nov–Dec 2026): POST /rest/v1/transactions?on_conflict=row_id returned HTTP 500
--   "ON CONFLICT DO UPDATE command cannot affect row a second time"
-- every minute with the same payload. The app re-sends the whole batch, so one duplicated row
-- blocked EVERY ticket in it. A duplicate happens when the same truck is weighed out twice
-- (same row_id) before the host uploads.
--
-- Fix: the first copy in a batch goes through as normal; any further copy of the same
-- row_id / ext_id in the same transaction is parked in ticket_conflicts (kind 'overwrite') for
-- an admin to resolve — nothing is lost, and the rest of the batch is accepted.
-- Applies to API roles only; the SQL editor (postgres) is untouched.
create or replace function public.iss_tx_batchdup() returns trigger
language plpgsql set search_path = public as $$
declare
  ks   text[];
  k    text;
  seen text;
  dup  boolean := false;
begin
  -- (SECURITY INVOKER on purpose: current_user must be the API role, not the owner)
  if current_user not in ('anon', 'authenticated', 'service_role') then return new; end if;
  begin
    ks := array[]::text[];
    if new.row_id is not null then ks := ks || ('r:' || new.row_id::text); end if;
    if new.ext_id is not null then ks := ks || ('e:' || new.ext_id::text); end if;
    if array_length(ks, 1) is null then return new; end if;
    seen := coalesce(current_setting('iss.batch_seen', true), '');
    foreach k in array ks loop
      if position(',' || k || ',' in seen) > 0 then dup := true; end if;
    end loop;
    if dup then
      perform public.iss_tx_park('overwrite',
        'batch:' || ks[1] || ':' || md5(to_jsonb(new)::text), null::public.transactions, new);
      return null;
    end if;
    foreach k in array ks loop seen := seen || ',' || k || ','; end loop;
    perform set_config('iss.batch_seen', seen, true);
  exception when others then
    raise warning 'iss_tx_batchdup: %', sqlerrm;      -- fail open: old behaviour
  end;
  return new;
end $$;

drop trigger if exists iss_tx_zbatchdup on public.transactions;
create trigger iss_tx_zbatchdup before insert on public.transactions
  for each row execute function public.iss_tx_batchdup();
-- rollback:  drop trigger iss_tx_zbatchdup on public.transactions;
