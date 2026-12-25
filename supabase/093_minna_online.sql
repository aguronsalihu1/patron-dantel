-- 093 (25.12.2026, Aguroni): 👗 Minna Fashion, shitja online e fustanave + verifikimi i porosisë.
-- Rolet e reja: 'minna_online' (shitësja) dhe 'minna_verifikues' (vendos: prodhim Gjilan / prodhim Prishtina e Re / nga stoku / kthe).
-- Verifikuesi sheh dosjen e porosisë PA klientin, pagesën dhe screenshot-et e bisedës: ato janë në tabelë dhe dosje fotosh të veçanta (RLS).
-- Asgjë nuk shkruhet në Pro-Data nga kjo faqe.

alter table public.prodata_perdoruesit drop constraint if exists prodata_perdoruesit_roli_check;
alter table public.prodata_perdoruesit add constraint prodata_perdoruesit_roli_check
  check (roli = any (array['admin','arka','shitese_online','shitese_fizike','depo','hr','levizje','minna_online','minna_verifikues']));

-- Rolet e Minnës nuk hyjnë te të dhënat e Patronit (faturat, klientët, komandat, regjistrimi i mallit)
create or replace function public.prodata_lejuar() returns boolean
language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.prodata_perdoruesit where user_id = auth.uid() and roli is not null and roli not in ('hr', 'minna_online', 'minna_verifikues'))
$$;
create or replace function public.prodata_lejo_regjistrim() returns boolean
language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.prodata_perdoruesit where user_id = auth.uid() and roli is not null and roli not in ('minna_online', 'minna_verifikues') and lejo_regjistrim)
$$;
create or replace function public.minna_shitese() returns boolean
language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.prodata_perdoruesit where user_id = auth.uid() and roli in ('admin', 'minna_online'))
$$;
create or replace function public.minna_verifikues() returns boolean
language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.prodata_perdoruesit where user_id = auth.uid() and roli in ('admin', 'minna_verifikues'))
$$;

create or replace function public.prodata_admin_cakto(p_user uuid, p_roli text, p_emri text default null::text) returns text
language plpgsql security definer set search_path to 'public' as $$
declare v_admina int;
begin
  if public.prodata_roli() is distinct from 'admin' then raise exception 'Vetëm Super Admin-i mund të ndryshojë qasjet'; end if;
  if p_roli is not null and p_roli not in ('admin','arka','shitese_online','shitese_fizike','depo','hr','levizje','minna_online','minna_verifikues') then raise exception 'Rol i pavlefshëm: %', p_roli; end if;
  if not exists (select 1 from auth.users where id = p_user) then raise exception 'Llogaria nuk ekziston'; end if;
  if p_user = auth.uid() and (p_roli is null or p_roli <> 'admin') then raise exception 'Nuk mund ta heqësh veten nga Super Admin'; end if;
  if p_roli is distinct from 'admin' and exists (select 1 from public.prodata_perdoruesit where user_id = p_user and roli = 'admin') then
    select count(*) into v_admina from public.prodata_perdoruesit where roli = 'admin';
    if v_admina <= 1 then raise exception 'Duhet të mbetet të paktën një Super Admin'; end if;
  end if;
  if p_roli is null then
    delete from public.prodata_perdoruesit where user_id = p_user;
    return 'Qasja u hoq';
  end if;
  insert into public.prodata_perdoruesit (user_id, roli, emri, shenim)
    values (p_user, p_roli, nullif(trim(p_emri), ''), 'Shtuar nga Super Admin më ' || to_char(now(), 'DD.MM.YYYY'))
    on conflict (user_id) do update set roli = excluded.roli, emri = coalesce(nullif(trim(p_emri), ''), public.prodata_perdoruesit.emri);
  return 'U ruajt';
end $$;

-- ---------- Tabelat ----------
create table public.minna_porosite (
  id uuid primary key,
  nr bigint generated always as identity unique,
  krijuar timestamptz not null default now(),
  ndryshuar timestamptz not null default now(),
  shitesja_id uuid not null,
  shitesja_emri text,
  statusi text not null default 'ne_verifikim' check (statusi in ('ne_verifikim', 'gjilan', 'prishtine', 'stok', 'kthyer', 'anuluar')),
  numri_rendor text check (length(numri_rendor) <= 30),
  lloji text not null check (lloji in ('ekzistues', 'i_ri', 'porosi_e_re')),
  artikulli_id text, kodi text check (length(kodi) <= 60),
  emri text not null check (length(emri) between 1 and 200),
  ngjyra text check (length(ngjyra) <= 100),
  madhesia text not null check (length(madhesia) <= 20),
  masat jsonb not null default '{}'::jsonb,
  intervenimet text check (length(intervenimet) <= 4000),
  pergj_masa text check (length(pergj_masa) <= 100), pergj_fustan text check (length(pergj_fustan) <= 100),
  data_porosise date not null, data_dorezimit date not null, data_nisjes date,
  fotot_produktit text[] not null check (cardinality(fotot_produktit) between 1 and 8),
  stoku_artikulli_id text, stoku_kodi text, stoku_magazina text, stoku_magazina_emri text,
  verifikimi_shenim text check (length(verifikimi_shenim) <= 2000),
  verifikuar_nga uuid, verifikuar_emri text, verifikuar_koha timestamptz,
  historiku jsonb not null default '[]'::jsonb
);
create index minna_porosite_krijuar on public.minna_porosite (krijuar desc);
create index minna_porosite_statusi on public.minna_porosite (statusi, krijuar desc);
create index minna_porosite_shitesja on public.minna_porosite (shitesja_id, krijuar desc);

create table public.minna_porosite_klienti (   -- vetëm shitëset e Minnës dhe Super Admini
  porosia_id uuid primary key references public.minna_porosite(id) on delete cascade,
  klienti_emri text not null check (length(klienti_emri) between 2 and 200),
  telefoni text check (length(telefoni) <= 60), kontakti text check (length(kontakti) <= 200),
  shteti text not null check (length(shteti) <= 100), qyteti text not null check (length(qyteti) <= 100),
  adresa text not null check (length(adresa) <= 500), kodi_postar text check (length(kodi_postar) <= 30),
  burimi text not null check (burimi in ('whatsapp', 'instagram', 'facebook', 'webfaqe', 'viber')),
  porosia_web text check (length(porosia_web) <= 50),
  cmimi numeric(12,2) not null check (cmimi > 0), paguar numeric(12,2) not null default 0 check (paguar >= 0),
  menyra_pageses text check (length(menyra_pageses) <= 40),
  fotot_bisedes text[] not null check (cardinality(fotot_bisedes) between 2 and 10),
  shenim text check (length(shenim) <= 2000),
  check (paguar <= cmimi)
);
create table public.minna_config (id int primary key default 1 check (id = 1), pergj_masa text, pergj_fustan text);

alter table public.minna_porosite enable row level security;
alter table public.minna_porosite_klienti enable row level security;
alter table public.minna_config enable row level security;
revoke all on public.minna_porosite, public.minna_porosite_klienti, public.minna_config from anon, authenticated;
grant select on public.minna_porosite, public.minna_porosite_klienti, public.minna_config to authenticated;
-- shkrimi bëhet vetëm përmes funksioneve më poshtë
create policy lexim on public.minna_porosite for select to authenticated using ((select public.minna_shitese()) or (select public.minna_verifikues()));
create policy lexim on public.minna_porosite_klienti for select to authenticated using ((select public.minna_shitese()));
create policy lexim on public.minna_config for select to authenticated using ((select public.minna_shitese()) or (select public.minna_verifikues()));
alter publication supabase_realtime add table public.minna_porosite;

-- ---------- Numri rendor (N6-####): i fundit në Pro-Data ose te porositë tona + 1 ----------
-- Një kod i shkruar gabim (p.sh. N6-6264) nuk e prish radhën: merren vetëm numrat deri 200 mbi artikullin e fundit të regjistruar.
create or replace function public.minna_nr_radhes() returns text
language plpgsql stable security definer set search_path to 'public' as $$
declare v_pre text; v_fundit bigint; v_max bigint;
begin
  if not (public.minna_shitese() or public.minna_verifikues()) then raise exception 'Pa qasje'; end if;
  select m[1], m[2]::bigint into v_pre, v_fundit
    from (select regexp_match(kodi, '/(N\d+-)(\d{1,9})') m, prodata_id from prodata_artikujt where kodi ~ '^K\d+-\d+/N\d+-\d{1,9}') x
    order by prodata_id::bigint desc limit 1;
  if v_pre is null then return null; end if;
  select max(n) into v_max from (
    select (regexp_match(kodi, '/' || v_pre || '(\d{1,9})'))[1]::bigint n from prodata_artikujt where kodi like '%/' || v_pre || '%'
    union all select (regexp_match(numri_rendor, '^' || v_pre || '(\d{1,9})$'))[1]::bigint from minna_porosite where statusi <> 'anuluar') z
    where n <= v_fundit + 200;
  return v_pre || lpad((coalesce(v_max, v_fundit) + 1)::text, 4, '0');
end $$;

create or replace function public.minna_nr_kontrollo(p_nr text, p_id uuid) returns void
language plpgsql stable security definer set search_path to 'public' as $$
declare v bigint;
begin
  if p_nr is null then return; end if;
  select nr into v from minna_porosite where upper(numri_rendor) = upper(p_nr) and id <> p_id and statusi not in ('anuluar', 'stok') limit 1;
  if v is not null then raise exception 'Numri rendor % është përdorur te porosia MF-%', p_nr, v; end if;
end $$;

-- ---------- Regjistrimi / ndryshimi nga shitësja ----------
create or replace function public.minna_regjistro(p jsonb) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare v_id uuid := (p->>'id')::uuid; v_ek minna_porosite; v_emri text; v_nr text := nullif(upper(btrim(p->>'numri_rendor')), ''); v_re boolean; v_out bigint;
  v_prod text[]; v_bis text[]; v_f text;
  t text;
begin
  if not public.minna_shitese() then raise exception 'Nuk ke qasje për të regjistruar porosi të Minnës'; end if;
  if v_id is null then raise exception 'Mungon ID-ja e porosisë'; end if;
  perform pg_advisory_xact_lock(hashtext('minna_porosite'));
  select emri into v_emri from prodata_perdoruesit where user_id = auth.uid();
  select * into v_ek from minna_porosite where id = v_id for update;
  v_re := v_ek.id is null;
  if v_re and coalesce((p->>'ndryshim')::boolean, false) then raise exception 'Porosia nuk u gjet'; end if;
  if not v_re then
    if v_ek.shitesja_id <> auth.uid() and public.prodata_roli() <> 'admin' then raise exception 'Porosinë e ndryshon vetëm shitësja që e regjistroi'; end if;
    if not coalesce((p->>'ndryshim')::boolean, false) then return jsonb_build_object('id', v_ek.id, 'nr', v_ek.nr); end if;   -- klikim i dyfishtë: e njëjta porosi
    if v_ek.statusi not in ('ne_verifikim', 'kthyer') then raise exception 'Porosia është verifikuar tashmë: nuk ndryshohet më nga shitësja'; end if;
  end if;
  select coalesce(array_agg(x), '{}') into v_prod from jsonb_array_elements_text(coalesce(p->'fotot_produktit', '[]')) x;
  select coalesce(array_agg(x), '{}') into v_bis from jsonb_array_elements_text(coalesce(p->'fotot_bisedes', '[]')) x;
  if cardinality(v_prod) < 1 then raise exception 'Duhet të paktën 1 foto e produktit'; end if;
  if cardinality(v_bis) < 2 then raise exception 'Duhen të paktën 2 screenshot nga biseda'; end if;
  foreach v_f in array v_prod loop if v_f !~ '^produkti/[0-9]{4}-[0-9]{2}/[0-9a-f]{24}\.jpg$' then raise exception 'Foto e pavlefshme'; end if; end loop;
  foreach v_f in array v_bis loop if v_f !~ '^biseda/[0-9]{4}-[0-9]{2}/[0-9a-f]{24}\.jpg$' then raise exception 'Foto e pavlefshme'; end if; end loop;
  if (p->>'data_dorezimit')::date < (p->>'data_porosise')::date then raise exception 'Data e dorëzimit është para datës së porosisë'; end if;
  perform minna_nr_kontrollo(v_nr, v_id);
  t := case when v_re then 'Porosia u regjistrua' when v_ek.statusi = 'kthyer' then 'U plotësua dhe u dërgua sërish për verifikim' else 'Porosia u ndryshua' end;
  if v_re then
    insert into minna_porosite (id, shitesja_id, shitesja_emri, numri_rendor, lloji, artikulli_id, kodi, emri, ngjyra, madhesia, masat, intervenimet, pergj_masa, pergj_fustan,
        data_porosise, data_dorezimit, fotot_produktit, historiku)
      values (v_id, auth.uid(), v_emri, v_nr, p->>'lloji', nullif(p->>'artikulli_id', ''), nullif(btrim(p->>'kodi'), ''), btrim(p->>'emri'), nullif(btrim(p->>'ngjyra'), ''), p->>'madhesia',
        coalesce(p->'masat', '{}'), nullif(btrim(p->>'intervenimet'), ''), nullif(btrim(p->>'pergj_masa'), ''), nullif(btrim(p->>'pergj_fustan'), ''),
        (p->>'data_porosise')::date, (p->>'data_dorezimit')::date, v_prod, jsonb_build_array(jsonb_build_object('koha', now(), 'kush', v_emri, 'cfare', t)))
      returning nr into v_out;
  else
    update minna_porosite set numri_rendor = v_nr, lloji = p->>'lloji', artikulli_id = nullif(p->>'artikulli_id', ''), kodi = nullif(btrim(p->>'kodi'), ''), emri = btrim(p->>'emri'),
        ngjyra = nullif(btrim(p->>'ngjyra'), ''), madhesia = p->>'madhesia', masat = coalesce(p->'masat', '{}'), intervenimet = nullif(btrim(p->>'intervenimet'), ''),
        pergj_masa = nullif(btrim(p->>'pergj_masa'), ''), pergj_fustan = nullif(btrim(p->>'pergj_fustan'), ''),
        data_porosise = (p->>'data_porosise')::date, data_dorezimit = (p->>'data_dorezimit')::date, fotot_produktit = v_prod, statusi = 'ne_verifikim', ndryshuar = now(),
        historiku = historiku || jsonb_build_object('koha', now(), 'kush', v_emri, 'cfare', t)
      where id = v_id returning nr into v_out;
  end if;
  insert into minna_porosite_klienti (porosia_id, klienti_emri, telefoni, kontakti, shteti, qyteti, adresa, kodi_postar, burimi, porosia_web, cmimi, paguar, menyra_pageses, fotot_bisedes, shenim)
    values (v_id, btrim(p->>'klienti_emri'), nullif(btrim(p->>'telefoni'), ''), nullif(btrim(p->>'kontakti'), ''), btrim(p->>'shteti'), btrim(p->>'qyteti'), btrim(p->>'adresa'),
      nullif(btrim(p->>'kodi_postar'), ''), p->>'burimi', nullif(btrim(p->>'porosia_web'), ''), (p->>'cmimi')::numeric, coalesce((p->>'paguar')::numeric, 0), nullif(p->>'menyra_pageses', ''), v_bis,
      nullif(btrim(p->>'shenim'), ''))
    on conflict (porosia_id) do update set klienti_emri = excluded.klienti_emri, telefoni = excluded.telefoni, kontakti = excluded.kontakti, shteti = excluded.shteti, qyteti = excluded.qyteti,
      adresa = excluded.adresa, kodi_postar = excluded.kodi_postar, burimi = excluded.burimi, porosia_web = excluded.porosia_web, cmimi = excluded.cmimi, paguar = excluded.paguar,
      menyra_pageses = excluded.menyra_pageses, fotot_bisedes = excluded.fotot_bisedes, shenim = excluded.shenim;
  return jsonb_build_object('id', v_id, 'nr', v_out);
end $$;

-- ---------- Vendimi i verifikuesit ----------
create or replace function public.minna_vendos(p_id uuid, p_vendimi text, p jsonb default '{}'::jsonb) returns void
language plpgsql security definer set search_path to 'public' as $$
declare v minna_porosite; v_emri text; v_nr text; v_shenim text := nullif(btrim(p->>'shenim'), ''); v_kodi text; v_mag text; t text;
begin
  if not public.minna_verifikues() then raise exception 'Vendimin e merr vetëm verifikuesi i porosive'; end if;
  if p_vendimi not in ('gjilan', 'prishtine', 'stok', 'kthyer') then raise exception 'Vendim i pavlefshëm'; end if;
  perform pg_advisory_xact_lock(hashtext('minna_porosite'));
  select emri into v_emri from prodata_perdoruesit where user_id = auth.uid();
  select * into v from minna_porosite where id = p_id for update;
  if v.id is null then raise exception 'Porosia nuk u gjet'; end if;
  if v.statusi = 'anuluar' then raise exception 'Porosia është anuluar'; end if;
  if v.ndryshuar <> coalesce((p->>'ndryshuar')::timestamptz, v.ndryshuar) then raise exception 'Porosia u ndryshua ndërkohë. Hape sërish dhe shikoje para se të vendosësh.'; end if;
  v_nr := coalesce(nullif(upper(btrim(p->>'numri_rendor')), ''), v.numri_rendor);
  if p_vendimi in ('gjilan', 'prishtine') then
    if v_nr is null then raise exception 'Shkruaj numrin rendor para se ta nisësh për prodhim'; end if;
    perform minna_nr_kontrollo(v_nr, p_id);
    t := case p_vendimi when 'gjilan' then 'U nis për prodhim në Gjilan' else 'U nis për prodhim në Prishtinë e Re' end;
  elsif p_vendimi = 'stok' then
    select a.kodi, m.emri into v_kodi, v_mag from prodata_stoku s join prodata_artikujt a on a.prodata_id = s.prodata_artikull_id left join prodata_magazinat m on m.kodi = s.magazina
      where s.prodata_artikull_id = p->>'artikulli_id' and s.magazina = p->>'magazina' and s.sasia > 0;
    if v_kodi is null then raise exception 'Ky fustan nuk ka stok në vendin e zgjedhur'; end if;
    t := 'Merret nga stoku: ' || v_kodi || ' te ' || coalesce(v_mag, p->>'magazina');
  else
    if v_shenim is null then raise exception 'Shkruaj arsyen e kthimit (p.sh. cilat materiale mungojnë)'; end if;
    t := 'U kthye te shitësja';
  end if;
  update minna_porosite set statusi = p_vendimi, numri_rendor = v_nr, verifikimi_shenim = v_shenim, verifikuar_nga = auth.uid(), verifikuar_emri = v_emri, verifikuar_koha = now(), ndryshuar = now(),
      data_nisjes = case when p_vendimi in ('gjilan', 'prishtine') then coalesce((p->>'data_nisjes')::date, (now() at time zone 'Europe/Belgrade')::date) end,
      stoku_artikulli_id = case when p_vendimi = 'stok' then p->>'artikulli_id' end, stoku_kodi = case when p_vendimi = 'stok' then v_kodi end,
      stoku_magazina = case when p_vendimi = 'stok' then p->>'magazina' end, stoku_magazina_emri = case when p_vendimi = 'stok' then coalesce(v_mag, p->>'magazina') end,
      historiku = historiku || jsonb_build_object('koha', now(), 'kush', v_emri, 'cfare', t, 'shenim', v_shenim)
    where id = p_id;
end $$;

create or replace function public.minna_anulo(p_id uuid, p_arsyeja text) returns void
language plpgsql security definer set search_path to 'public' as $$
declare v minna_porosite; v_emri text;
begin
  if not public.minna_shitese() then raise exception 'Pa qasje'; end if;
  if nullif(btrim(p_arsyeja), '') is null then raise exception 'Shkruaj arsyen e anulimit'; end if;
  select emri into v_emri from prodata_perdoruesit where user_id = auth.uid();
  select * into v from minna_porosite where id = p_id for update;
  if v.id is null then raise exception 'Porosia nuk u gjet'; end if;
  if public.prodata_roli() <> 'admin' and (v.shitesja_id <> auth.uid() or v.statusi not in ('ne_verifikim', 'kthyer')) then
    raise exception 'Porosinë e verifikuar ose të një shitëseje tjetër e anulon vetëm Super Admini'; end if;
  update minna_porosite set statusi = 'anuluar', ndryshuar = now(),
    historiku = historiku || jsonb_build_object('koha', now(), 'kush', v_emri, 'cfare', 'Porosia u anulua', 'shenim', left(btrim(p_arsyeja), 500)) where id = p_id;
end $$;

-- ---------- Kërkimi i fustanave: stoku në çdo vend; çmimin e sheh vetëm shitësja ----------
create or replace function public.minna_fustanat(p_q text default null, p_vetem_stok boolean default true, p_limit int default 120)
returns table (prodata_id text, kodi text, emri text, njesia text, cmimi numeric, stoku jsonb, foto text, zene bigint[])
language sql stable security definer set search_path to 'public' as $$
  with f as (select string_to_array(regexp_replace(lower(btrim(coalesce(p_q, ''))), '\s+', ' ', 'g'), ' ') fj, btrim(coalesce(p_q, '')) = '' bosh),
  a as (
    select x.prodata_id, x.kodi, x.emri, x.njesia, x.cmimi, (coalesce(x.emri, '') ~* 'dress|fustan' or coalesce(x.kodi, '') ~* '^K\d+-') fustan
    from prodata_artikujt x, f
    where (select minna_shitese() or minna_verifikues()) and coalesce(x.aktiv, true)
      and (f.bosh or not exists (select 1 from unnest(f.fj) w where position(w in lower(coalesce(x.emri, '') || ' ' || coalesce(x.kodi, '') || ' ' || coalesce(x.barkodi, ''))) = 0))
  ), b as (
    select a.*, (select jsonb_agg(jsonb_build_object('mag', s.magazina, 'emri', coalesce(m.emri, s.magazina), 'sasia', s.sasia) order by s.magazina)
                   from prodata_stoku s left join prodata_magazinat m on m.kodi = s.magazina where s.prodata_artikull_id = a.prodata_id and s.sasia > 0) st
    from a, f where not f.bosh or a.fustan
  )
  select b.prodata_id, b.kodi, b.emri, b.njesia, case when minna_shitese() then b.cmimi end, coalesce(b.st, '[]'::jsonb),
    (select ft.rruga from artikujt_fotot ft where ft.artikulli_id::text = b.prodata_id order by ft.krijuar desc limit 1),
    (select array_agg(p.nr) from minna_porosite p where p.statusi = 'stok' and p.stoku_artikulli_id = b.prodata_id and p.verifikuar_koha > now() - interval '60 days')
  from b where not p_vetem_stok or b.st is not null
  order by b.fustan desc, (b.st is null), b.prodata_id::bigint desc
  limit least(greatest(coalesce(p_limit, 120), 1), 300)
$$;

revoke execute on function public.minna_shitese(), public.minna_verifikues(), public.minna_nr_radhes(), public.minna_nr_kontrollo(text, uuid), public.minna_regjistro(jsonb),
  public.minna_vendos(uuid, text, jsonb), public.minna_anulo(uuid, text), public.minna_fustanat(text, boolean, int) from public, anon;
grant execute on function public.minna_shitese(), public.minna_verifikues(), public.minna_nr_radhes(), public.minna_regjistro(jsonb),
  public.minna_vendos(uuid, text, jsonb), public.minna_anulo(uuid, text), public.minna_fustanat(text, boolean, int) to authenticated;
revoke execute on function public.minna_nr_kontrollo(text, uuid) from authenticated;

-- ---------- Fotot: produkti/ (të gjithë rolet e Minnës) dhe biseda/ (vetëm shitëset) ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values ('minna-fotot', 'minna-fotot', false, 10485760, array['image/jpeg']) on conflict (id) do nothing;
create policy minna_fotot_ngarkim on storage.objects for insert to authenticated with check (bucket_id = 'minna-fotot' and (select public.minna_shitese()) and name ~ '^(produkti|biseda)/[0-9]{4}-[0-9]{2}/[0-9a-f]{24}\.jpg$');
create policy minna_fotot_lexim on storage.objects for select to authenticated using (bucket_id = 'minna-fotot' and ((select public.minna_shitese()) or (name like 'produkti/%' and (select public.minna_verifikues()))));
create policy produktet_fotot_lexim_minna on storage.objects for select to authenticated using (bucket_id = 'produktet-fotot' and ((select public.minna_shitese()) or (select public.minna_verifikues())));

-- ---------- "S'e kemi" për shitësen e Minnës ----------
create policy krijim_minna on public.kerkesat_mungese for insert to authenticated with check ((select public.minna_shitese()) and krijuar_nga = auth.uid());
create policy kerkesat_fotot_ngarkim_minna on storage.objects for insert to authenticated with check (bucket_id = 'kerkesat-fotot' and (select public.minna_shitese()));
