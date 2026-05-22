alter table profiles            enable row level security;
alter table sessions            enable row level security;
alter table transcripts         enable row level security;
alter table scorecards          enable row level security;
alter table progress_summaries  enable row level security;
alter table scenarios           enable row level security;
alter table personas            enable row level security;

create policy own_profile on profiles
  for all using (id = auth.uid()) with check (id = auth.uid());

create policy own_sessions on sessions
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy own_transcripts on transcripts
  for select using (exists (
    select 1 from sessions s where s.id = transcripts.session_id and s.user_id = auth.uid()));

create policy own_scorecards on scorecards
  for select using (exists (
    select 1 from sessions s where s.id = scorecards.session_id and s.user_id = auth.uid()));

create policy own_progress on progress_summaries
  for select using (user_id = auth.uid());

create policy read_scenarios on scenarios
  for select using (auth.role() = 'authenticated');
create policy read_personas on personas
  for select using (auth.role() = 'authenticated');
-- service_role bypasses RLS automatically; webhook/scoring writes use it.
