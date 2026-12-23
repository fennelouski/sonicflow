-- Where reports from Send feedback are kept. Everything is in the `feedback` schema, which Supabase's web API doesn't
-- serve, and only the `report` function (service_role) may call the public.feedback_* functions below.
create schema if not exists feedback;
revoke all on schema feedback from public, anon, authenticated;

create table feedback.settings (one boolean primary key default true check (one), salt text not null default gen_random_uuid()::text || gen_random_uuid()::text);
insert into feedback.settings default values;

create table feedback.reports (
  id uuid primary key,                       -- made by the app, so sending again after a dropped connection can't double up
  secret_hash text not null,                 -- of a random value only the sending app has
  created_at timestamptz not null default now(),
  complete boolean not null default false,   -- every file arrived
  -- For sorting through them.
  status text not null default 'new' check (status in ('new', 'open', 'done')),
  note text not null default '',
  -- What the person said and pointed at.
  kind text not null check (kind in ('crash', 'failed_command', 'moment', 'note')),
  message text not null default '',
  moment_at timestamptz, moment_kind text, moment_text text,
  -- The command it's about, when there is one.
  command_name text, command_app text, failed_step text, failure text,
  -- Where it happened.
  app_version text not null, macos text not null, mac text, design text,
  daws jsonb not null default '[]',          -- [{name, version}]
  health jsonb not null default '[]',        -- [{name, status}]
  -- What led up to it.
  events jsonb not null default '[]',        -- [{at, kind, text}]
  failed_runs jsonb not null default '[]',   -- [{command, app, at, headline, failure, steps: [{index, what, status, ms, message}]}]
  crash jsonb,                               -- {summary, report}
  stack_trace text,
  left_out text[] not null default '{}',     -- parts the person chose not to send
  ip_hash text                               -- salted, for the hourly limit, cleared after two days
);
create index on feedback.reports (created_at desc);
create index on feedback.reports (ip_hash, created_at) where ip_hash is not null;

create table feedback.files (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references feedback.reports on delete cascade,
  position int not null,
  kind text not null check (kind in ('picture', 'recording', 'file')),
  name text not null, mime text not null, bytes bigint not null, seconds real,
  path text not null unique,
  unique (report_id, position)
);

-- One file, opened from the inbox. Made only by feedback.open_link, in SQL, so only the project's owner can make one.
create table feedback.open_links (token text primary key, file_id uuid not null references feedback.files on delete cascade, expires_at timestamptz not null);
create index on feedback.open_links (file_id);

alter table feedback.settings enable row level security;
alter table feedback.reports enable row level security;
alter table feedback.files enable row level security;
alter table feedback.open_links enable row level security;

create function feedback.open_link(file uuid) returns text language sql set search_path = '' as $$
  insert into feedback.open_links values (replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''), file, now() + interval '10 minutes') returning token
$$;

-- Private, no file over 25 MB, and nothing a browser would run. Files go straight here from the app with upload links.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values ('feedback', 'feedback', false, 26214400,
  '{image/png,image/jpeg,image/gif,image/heic,image/tiff,audio/mp4,audio/mpeg,audio/wav,audio/aiff,application/octet-stream}');

-- Saves a report and returns where its files go: [{path, mime}]. The same id and secret again gives the same answer.
create function public.feedback_begin(r jsonb, ip text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  rid uuid := (r->>'id')::uuid;
  secret text := encode(sha256(convert_to(r->>'secret', 'UTF8')), 'hex');
  who text; was feedback.reports;
begin
  -- One at a time, so parallel requests can't slip past the limits together.
  perform pg_advisory_xact_lock(7381001);
  select * into was from feedback.reports where id = rid;
  if not found then
    select encode(sha256(convert_to(salt || ip, 'UTF8')), 'hex') into who from feedback.settings;
    if (select count(*) from feedback.reports where ip_hash = who and created_at > now() - interval '1 hour') >= 10
      or (select count(*) from feedback.reports where created_at > now() - interval '1 day') >= 200 then
      return '{"error":"busy"}';
    end if;
    if coalesce((select sum((metadata->>'size')::bigint) from storage.objects where bucket_id = 'feedback'), 0)
       + coalesce((select sum((f->>'bytes')::bigint) from jsonb_array_elements(r->'files') f), 0) > 800000000
       or pg_database_size(current_database()) > 400000000 then
      return '{"error":"full"}';
    end if;
    insert into feedback.reports (id, secret_hash, kind, message, moment_at, moment_kind, moment_text, command_name, command_app, failed_step, failure,
        app_version, macos, mac, design, daws, health, events, failed_runs, crash, stack_trace, left_out, ip_hash, complete)
    values (rid, secret, r->>'kind', r->>'message', (r->'moment'->>'at')::timestamptz, r->'moment'->>'kind', r->'moment'->>'text',
        r->'command'->>'name', r->'command'->>'app', r->'command'->>'step', r->'command'->>'failure',
        r->>'app_version', r->>'macos', r->>'mac', r->>'design', r->'daws', r->'health', r->'events', r->'failed_runs', nullif(r->'crash', 'null'), r->>'stack_trace',
        array(select jsonb_array_elements_text(r->'left_out')), who, jsonb_array_length(r->'files') = 0);
    insert into feedback.files (report_id, position, kind, name, mime, bytes, seconds, path)
    select rid, n, f->>'kind', f->>'name', f->>'mime', (f->>'bytes')::bigint, (f->>'seconds')::real, rid || '/' || n
    from jsonb_array_elements(r->'files') with ordinality x(f, n);
  elsif was.secret_hash <> secret then
    return '{"error":"taken"}';
  end if;
  return jsonb_build_object('files', coalesce((select jsonb_agg(jsonb_build_object('path', path, 'mime', mime) order by position) from feedback.files where report_id = rid), '[]'));
end $$;

-- Marks a report complete once every file is there. Returns the positions still missing.
create function public.feedback_finish(rid uuid, secret text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare missing jsonb;
begin
  if not exists (select 1 from feedback.reports where id = rid and secret_hash = encode(sha256(convert_to(secret, 'UTF8')), 'hex')) then return '{"error":"unknown"}'; end if;
  update feedback.files f set bytes = (o.metadata->>'size')::bigint from storage.objects o where f.report_id = rid and o.bucket_id = 'feedback' and o.name = f.path;
  select coalesce(jsonb_agg(f.position order by f.position), '[]') into missing from feedback.files f
    where f.report_id = rid and not exists (select 1 from storage.objects o where o.bucket_id = 'feedback' and o.name = f.path);
  if missing = '[]' then update feedback.reports set complete = true where id = rid; end if;
  return jsonb_build_object('missing', missing);
end $$;

create function public.feedback_open(link text) returns jsonb language sql security definer set search_path = '' as $$
  select jsonb_build_object('path', f.path, 'name', f.name, 'mime', f.mime) from feedback.open_links l join feedback.files f on f.id = l.file_id
  where l.token = link and l.expires_at > now()
$$;

-- Clears what isn't needed any more, and returns files whose report was deleted, for the function to remove.
create function public.feedback_tidy() returns text[] language plpgsql security definer set search_path = '' as $$
begin
  delete from feedback.open_links where expires_at < now();
  update feedback.reports set ip_hash = null where ip_hash is not null and created_at < now() - interval '2 days';
  return array(select name from storage.objects o where bucket_id = 'feedback' and not exists (select 1 from feedback.files f where f.path = o.name) limit 100);
end $$;

revoke execute on function public.feedback_begin, public.feedback_finish, public.feedback_open, public.feedback_tidy from public, anon, authenticated;
grant execute on function public.feedback_begin, public.feedback_finish, public.feedback_open, public.feedback_tidy to service_role;

-- Runs the clean-up, and keeps a free project in use so it isn't paused.
create extension if not exists pg_cron;
create extension if not exists pg_net with schema extensions;
select cron.schedule('feedback-tidy', '17 */6 * * *', $$select net.http_get('https://jfwxtcofrkbwqlopycaa.supabase.co/functions/v1/report')$$);
