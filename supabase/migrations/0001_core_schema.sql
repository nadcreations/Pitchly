create type role_type as enum ('closer','setter','coach','agency','other');
create type scenario_stage as enum ('discovery','pitch','objection','price_close','follow_up');
create type difficulty_level as enum ('easy','medium','hard');
create type session_status as enum ('created','in_progress','completed','scoring','scored','failed','abandoned');

create table profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text,
  role role_type not null default 'closer',
  typical_deal_value numeric,
  created_at timestamptz not null default now()
);

create table scenarios (
  id uuid primary key default gen_random_uuid(),
  slug text unique not null,
  title text not null,
  stage scenario_stage not null,
  difficulty difficulty_level not null,
  description text not null,
  is_active boolean not null default true,
  sort_order int not null default 0
);

create table personas (
  id uuid primary key default gen_random_uuid(),
  scenario_id uuid not null references scenarios(id) on delete cascade,
  name text not null,
  voice_id text not null,
  system_prompt text not null,
  difficulty difficulty_level not null
);

create table sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references profiles(id) on delete cascade,
  scenario_id uuid not null references scenarios(id),
  persona_id uuid not null references personas(id),
  status session_status not null default 'created',
  vendor_call_id text unique,
  started_at timestamptz,
  ended_at timestamptz,
  duration_seconds int,
  created_at timestamptz not null default now()
);

create table transcripts (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null unique references sessions(id) on delete cascade,
  turns jsonb not null default '[]'::jsonb,
  raw_vendor_payload jsonb,
  created_at timestamptz not null default now()
);

create table scorecards (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null unique references sessions(id) on delete cascade,
  overall int not null,
  letter text not null,
  dimensions jsonb not null,
  strengths jsonb not null,
  gaps jsonb not null,
  better_lines jsonb not null,
  summary text not null,
  rubric_version text not null,
  model_version text not null,
  created_at timestamptz not null default now()
);

create table progress_summaries (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references profiles(id) on delete cascade,
  sessions_completed int not null default 0,
  avg_overall numeric not null default 0,
  per_dimension_avg jsonb not null default '{}'::jsonb,
  best_grade text,
  last_session_at timestamptz,
  streak_days int not null default 0,
  updated_at timestamptz not null default now()
);

create index idx_sessions_user_created on sessions (user_id, created_at desc);
create index idx_sessions_vendor_call on sessions (vendor_call_id);
create index idx_scorecards_session on scorecards (session_id);
create index idx_transcripts_session on transcripts (session_id);
