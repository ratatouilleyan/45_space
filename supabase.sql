-- 45/space sync table. Paste all of this into Supabase > SQL Editor > New query, then Run.
-- Each row is one saved item (task, session, memo, …). Every user only sees their own rows.

create table if not exists public.docs (
  uid        uuid        not null default auth.uid() references auth.users on delete cascade,
  path       text        not null,
  data       jsonb,
  deleted    boolean     not null default false,
  updated    bigint      not null default 0,
  synced_at  timestamptz not null default now(),
  primary key (uid, path)
);
create index if not exists docs_uid_synced on public.docs (uid, synced_at);

-- Signed-in users may use the table (rows are still limited to their own by the policy below).
grant select, insert, update, delete on public.docs to authenticated;

alter table public.docs enable row level security;
drop policy if exists "own rows" on public.docs;
create policy "own rows" on public.docs
  for all to authenticated
  using (uid = auth.uid())
  with check (uid = auth.uid());

-- Stamp the server time on every write, and never let an older edit overwrite a newer one.
create or replace function public.docs_touch() returns trigger
language plpgsql as $$
begin
  if tg_op = 'UPDATE' and new.updated < old.updated then
    return old;
  end if;
  new.synced_at := clock_timestamp();
  return new;
end $$;

drop trigger if exists docs_touch on public.docs;
create trigger docs_touch before insert or update on public.docs
  for each row execute function public.docs_touch();
