-- 094 (25.12.2026, Aguroni): 👗 Super Admini i Minna Fashion ('minna_admin'): sheh, verifikon dhe ndjek krejt shitjet e Minnës, por jo Patronin.
-- + titulli i lirë i llogarisë (p.sh. "Developer") që del në krye në vend të "Super Admin"; të drejtat vijnë gjithmonë nga roli.

alter table public.prodata_perdoruesit add column if not exists titulli text check (length(titulli) <= 40);
alter table public.prodata_perdoruesit drop constraint if exists prodata_perdoruesit_roli_check;
alter table public.prodata_perdoruesit add constraint prodata_perdoruesit_roli_check
  check (roli = any (array['admin','arka','shitese_online','shitese_fizike','depo','hr','levizje','minna_online','minna_verifikues','minna_admin']));

create or replace function public.prodata_lejuar() returns boolean
language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.prodata_perdoruesit where user_id = auth.uid() and roli is not null and roli not in ('hr', 'minna_online', 'minna_verifikues', 'minna_admin'))
$$;
create or replace function public.prodata_lejo_regjistrim() returns boolean
language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.prodata_perdoruesit where user_id = auth.uid() and roli is not null and roli not in ('minna_online', 'minna_verifikues', 'minna_admin') and lejo_regjistrim)
$$;
create or replace function public.minna_shitese() returns boolean
language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.prodata_perdoruesit where user_id = auth.uid() and roli in ('admin', 'minna_admin', 'minna_online'))
$$;
create or replace function public.minna_verifikues() returns boolean
language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.prodata_perdoruesit where user_id = auth.uid() and roli in ('admin', 'minna_admin', 'minna_verifikues'))
$$;
create or replace function public.minna_admin() returns boolean
language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.prodata_perdoruesit where user_id = auth.uid() and roli in ('admin', 'minna_admin'))
$$;
revoke execute on function public.minna_admin() from public, anon;
grant execute on function public.minna_admin() to authenticated;

-- funksionet ekzistuese: ndërrohet vetëm kontrolli i rolit, pjesa tjetër mbetet fjalë për fjalë
do $mig$
declare f record; d text; r text;
begin
  for f in select * from (values ('public.minna_regjistro(jsonb)', 'public.prodata_roli() <> ''admin''', 'not public.minna_admin()'),
      ('public.minna_anulo(uuid,text)', 'public.prodata_roli() <> ''admin''', 'not public.minna_admin()'),
      ('public.prodata_admin_cakto(uuid,text,text)', '''minna_verifikues''', '''minna_verifikues'',''minna_admin''')) x(fn, a, b) loop
    d := pg_get_functiondef(f.fn::regprocedure);
    if (length(d) - length(replace(d, f.a, ''))) / length(f.a) <> 1 then raise exception '%: teksti nuk u gjet saktësisht një herë', f.fn; end if;
    r := replace(d, f.a, f.b); execute r;
  end loop;
end $mig$;

-- "S'e kemi": Super Admini i Minnës i sheh kërkesat e shitëseve të Minnës (jo të Patronit)
create or replace function public.minna_anetar(p_user uuid) returns boolean
language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.prodata_perdoruesit where user_id = p_user and roli in ('minna_online', 'minna_verifikues', 'minna_admin'))
$$;
revoke execute on function public.minna_anetar(uuid) from public, anon;
grant execute on function public.minna_anetar(uuid) to authenticated;
create policy lexim_minna_admin on public.kerkesat_mungese for select to authenticated using ((select public.minna_admin()) and public.minna_anetar(krijuar_nga));
create policy kerkesat_fotot_lexim_minna on storage.objects for select to authenticated using (bucket_id = 'kerkesat-fotot' and (select public.minna_admin()) and public.minna_anetar(owner));

-- Paneli: porositë online (sistemi ynë) dhe shitjet e dyqaneve të Minnës nga Pro-Data (vetëm lexim): 003 Showroom, 005 Online, 008 Prizren
create or replace function public.minna_paneli(p_prej date, p_deri date) returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare v jsonb;
begin
  if not public.minna_admin() then raise exception 'Panelin e sheh vetëm Super Admini'; end if;
  with o as (
    select p.*, k.cmimi, k.paguar, k.burimi from minna_porosite p join minna_porosite_klienti k on k.porosia_id = p.id
    where p.statusi <> 'anuluar' and p.krijuar >= (p_prej::timestamp at time zone 'Europe/Belgrade') and p.krijuar < (p_deri::timestamp at time zone 'Europe/Belgrade')
  ), s as (
    select x.*, (x.data at time zone 'Europe/Belgrade')::date dita, coalesce(m.emri, case x.magazina when '008' then 'Minna Prizren' end, x.magazina) vendi
    from prodata_shitjet x left join prodata_magazinat m on m.kodi = x.magazina
    where x.magazina in ('003', '005', '008') and coalesce(x.databaza, 'MINNA SH.P.K.') = 'MINNA SH.P.K.'
      and x.data >= (p_prej::timestamp at time zone 'Europe/Belgrade') and x.data < (p_deri::timestamp at time zone 'Europe/Belgrade')
  )
  select jsonb_build_object(
    'online', (select jsonb_build_object('n', count(*), 'shuma', coalesce(sum(cmimi), 0), 'paguar', coalesce(sum(paguar), 0)) from o),
    'statuset', (select coalesce(jsonb_object_agg(statusi, n), '{}') from (select statusi, count(*) n from o group by 1) z),
    'shiteset', (select coalesce(jsonb_agg(z order by z.shuma desc), '[]') from (select coalesce(shitesja_emri, '—') emri, count(*) n, sum(cmimi) shuma, sum(paguar) paguar from o group by 1) z),
    'burimet', (select coalesce(jsonb_agg(z order by z.shuma desc), '[]') from (select burimi emri, count(*) n, sum(cmimi) shuma from o group by 1) z),
    'dyqanet', (select coalesce(jsonb_agg(z order by z.shuma desc), '[]') from (select vendi emri, count(*) n, sum(totali) shuma from s group by 1) z),
    'agjentet', (select coalesce(jsonb_agg(z order by z.shuma desc), '[]') from (select coalesce(nullif(agjenti, ''), 'pa emër') emri, count(*) n, sum(totali) shuma from s group by 1) z),
    'fundit', (select coalesce(jsonb_agg(z), '[]') from (select nr, dita, vendi, klienti, agjenti, totali from s order by data desc, prodata_id desc limit 50) z),
    'perditesuar', (select max(perditesuar) from prodata_shitjet)) into v;
  return v;
end $$;
revoke execute on function public.minna_paneli(date, date) from public, anon;
grant execute on function public.minna_paneli(date, date) to authenticated;
