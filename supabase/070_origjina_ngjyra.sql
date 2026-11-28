-- 070 (28.11.2026): (1) Super Admini cakton me dorë origjinën (Turqi / Kinë / Indi) për çdo kod rrënjë (të gjitha ngjyrat bashkë),
-- te faqja e përkohshme "🌍 Origjina"; caktimi ka përparësi ndaj rregullit automatik të 069 (vetëm për grupet e origjinës, jo bazike/copa).
-- (2) "Gjej artikullin" kërkon edhe sipas ngjyrës (numri pas "/" te kodi = tabela ngjyrat).
create table if not exists public.artikujt_origjina (
  rrenja text primary key,
  origjina text not null check (origjina in ('turqi', 'kine', 'indi')),
  caktuar_nga uuid default auth.uid(),
  caktuar timestamptz not null default now()
);
alter table public.artikujt_origjina enable row level security;
create policy artikujt_origjina_lexim on public.artikujt_origjina for select to authenticated using ((select prodata_lejuar()));
create policy artikujt_origjina_shto on public.artikujt_origjina for insert to authenticated with check ((select prodata_roli()) = 'admin');
create policy artikujt_origjina_ndrysho on public.artikujt_origjina for update to authenticated using ((select prodata_roli()) = 'admin') with check ((select prodata_roli()) = 'admin');
create policy artikujt_origjina_fshi on public.artikujt_origjina for delete to authenticated using ((select prodata_roli()) = 'admin');

create or replace function public.rrenja_kodit(kodi text) returns text language sql immutable as $$
  select regexp_replace(coalesce(kodi, ''), '/.*$', '')
$$;
create or replace function public.ngjyra_kodit(kodi text) returns int language sql immutable as $$
  select nullif(substring(coalesce(kodi, '') from '/(\d{1,2})(?!\d)'), '')::int
$$;
-- nëngrupi sipas grupit përfundimtar (pas caktimit me dorë)
create or replace function public.nengrupi_sipas(grupi text, kodi text, emri text)
returns text language sql immutable as $$
  select case when grupi = 'bazike' then
      case
        when coalesce(emri, '') ~* 'knit' then 'Knit'
        when coalesce(emri, '') ~* '(saten|mendafsh|m.ndafsh|silk)' then 'Saten'
        when coalesce(emri, '') ~* 'organt' then 'Organtin'
        when coalesce(emri, '') ~* '(zhorzh|shifon|chiffon|krep|crepe)' then 'Zhorzhet & krep'
        when coalesce(emri, '') ~* '(tyl|tull)' then 'Tyl'
        when coalesce(emri, '') ~* 'gom' then 'Gomë'
        when coalesce(emri, '') ~* 'biser' then 'Bisera'
        when coalesce(emri, '') ~* '(ostar|astar)' then 'Astar'
        when coalesce(emri, '') ~* 'dant' then 'Dantella'
        else 'Të tjera' end
    else
      case
        when coalesce(emri, '') ~* '(dant|dntel)' then 'Dantella'
        when coalesce(emri, '') ~* '(tyl|tull|rrjet|gjerdan)' then 'Tyl & rrjeta'
        when kodi ~* '^(A-|A\d|AT|CA|K-)'
          or coalesce(emri, '') ~* '(rruz|rruaz|gur|perl|kristal|varg|aplik|lule|vega|fije|lidh|korp|shirit|korset|hekur|paspul|patent|zinxh|kops|biser|mbushje|gjilper|penj|fjong)' then 'Aksesorë'
        when coalesce(emri, '') ~* '(fustan|dress|wedding|nuse)' then 'Fustane'
        else 'Të tjera' end
    end
$$;
create or replace function public.nengrupi_artikullit(kodi text, emri text, cmimi numeric)
returns text language sql immutable as $$
  select public.nengrupi_sipas(public.grupi_artikullit(kodi, emri, cmimi), kodi, emri)
$$;

-- artikujt e galerisë me grupin përfundimtar (përdoret nga të tri funksionet më poshtë)
create or replace function public.patron_artikujt_galeria()
returns table(prodata_id text, kodi text, barkodi text, emri text, njesia text, cmimi numeric, grupi text, grupi_auto text, nengrupi text, rrenja text, ngjyra int)
language sql stable security definer set search_path to 'public' as $$
  with st as (
    select s.prodata_artikull_id id, sum(s.sasia) sasia from prodata_stoku s where s.magazina = '002' group by 1
  ), baza as (
    select id from st where sasia > 0
    union select r.artikulli_id from regjistrimet_mallit r where r.artikulli_id is not null and r.statusi = 'kryer' and coalesce(r.magazina, '002') = '002'
    union select f.artikulli_id from artikujt_fotot f where f.artikulli_id is not null
  ), a as (
    select x.prodata_id, x.kodi, x.barkodi, x.emri, x.njesia, x.cmimi, grupi_artikullit(x.kodi, x.emri, x.cmimi) ga, rrenja_kodit(x.kodi) rr
    from prodata_artikujt x join baza on baza.id = x.prodata_id
    where coalesce(x.aktiv, true) and coalesce(x.kodi, '') !~* '^PAKOD' and (select prodata_lejuar())
  ), g as (
    select a.*, case when a.ga in ('turqi', 'kine', 'indi', 'turqi_kine') then coalesce(o.origjina, a.ga) else a.ga end gf
    from a left join artikujt_origjina o on o.rrenja = a.rr
  )
  select g.prodata_id, g.kodi, g.barkodi, g.emri, g.njesia, g.cmimi, g.gf, g.ga, nengrupi_sipas(g.gf, g.kodi, g.emri), g.rr, ngjyra_kodit(g.kodi) from g
$$;
revoke all on function public.patron_artikujt_galeria() from public, anon;

create or replace function public.patron_grupet()
returns table(grupi text, nengrupi text, nr bigint, me_foto bigint)
language sql stable security definer set search_path to 'public' as $$
  with ft as (select distinct f.artikulli_id id from artikujt_fotot f where f.artikulli_id is not null)
  select a.grupi, a.nengrupi, count(*), count(ft.id) from patron_artikujt_galeria() a left join ft on ft.id = a.prodata_id group by 1, 2
$$;

drop function if exists public.patron_artikujt_grupi(text, text, text, boolean, integer, integer);
create or replace function public.patron_artikujt_grupi(p_kerko text default null, p_grupi text default null, p_nengrupi text default null,
  p_vetem_foto boolean default false, p_limit integer default 40, p_offset integer default 0, p_ngjyra integer default null)
returns table(rendi bigint, gjithsej bigint, prodata_id text, kodi text, barkodi text, emri text, njesia text, cmimi numeric, grupi text, nengrupi text,
  sasia numeric, foto text, nr_foto bigint, shitur numeric, e_fundit date)
language sql stable security definer set search_path to 'public' as $$
  with st as (
    select s.prodata_artikull_id id, sum(s.sasia) sasia from prodata_stoku s where s.magazina = '002' group by 1
  ), af as (
    select * from patron_artikujt_galeria() a
    where (p_grupi is null or a.grupi = p_grupi) and (p_nengrupi is null or a.nengrupi = p_nengrupi) and (p_ngjyra is null or a.ngjyra = p_ngjyra)
  ), ft as (
    select distinct on (f.artikulli_id) f.artikulli_id id, f.rruga, f.krijuar, count(*) over (partition by f.artikulli_id) n,
           string_agg(coalesce(f.kodi_foto, ''), ' ') over (partition by f.artikulli_id) kodet_foto
    from artikujt_fotot f where f.artikulli_id is not null order by f.artikulli_id, f.krijuar desc
  ), sh as (
    select r.artikulli_id id, sum(r.sasia) sasia, max(r.data) e_fundit from prodata_shitjet_rreshtat r where r.magazina = '002' group by 1
  ), rr as (
    select row_number() over (order by (ft.rruga is null), ft.krijuar desc nulls last, af.emri, af.prodata_id) rendi, count(*) over () gjithsej,
           af.prodata_id, af.kodi, af.barkodi, af.emri, af.njesia, af.cmimi, af.grupi, af.nengrupi, coalesce(st.sasia, 0) sasia, ft.rruga foto,
           coalesce(ft.n, 0) nr_foto, coalesce(sh.sasia, 0) shitur, sh.e_fundit
    from af left join ft on ft.id = af.prodata_id left join st on st.id = af.prodata_id left join sh on sh.id = af.prodata_id
    where (not p_vetem_foto or ft.rruga is not null)
      and (p_kerko is null or btrim(p_kerko) = '' or position(lower(btrim(p_kerko)) in lower(coalesce(af.emri, '') || ' ' || coalesce(af.kodi, '') || ' ' || coalesce(af.barkodi, '') || ' ' || coalesce(ft.kodet_foto, ''))) > 0)
  )
  select rr.rendi, rr.gjithsej, rr.prodata_id, rr.kodi, rr.barkodi, rr.emri, rr.njesia, rr.cmimi, rr.grupi, rr.nengrupi, rr.sasia, rr.foto, rr.nr_foto, rr.shitur, rr.e_fundit
  from rr where rr.rendi > coalesce(p_offset, 0) and rr.rendi <= coalesce(p_offset, 0) + least(greatest(coalesce(p_limit, 40), 1), 200)
  order by rr.rendi
$$;

-- Lista për faqen "🌍 Origjina": një rresht për çdo kod rrënjë (vetëm Super Admini)
-- p_filtri: 'pa_caktuar' (Turqi ose Kinë, pa caktim), 'turqi' | 'kine' | 'indi' (grupi përfundimtar), null = të gjitha
create or replace function public.origjina_lista(p_filtri text default 'pa_caktuar', p_kerko text default null, p_limit integer default 40, p_offset integer default 0)
returns table(rendi bigint, gjithsej bigint, rrenja text, emri text, cmimi numeric, nr bigint, foto text, grupi_auto text, origjina text)
language sql stable security definer set search_path to 'public' as $$
  with a as (
    select * from patron_artikujt_galeria() a where a.grupi_auto in ('turqi', 'kine', 'indi', 'turqi_kine') and (select prodata_roli()) = 'admin'
  ), r as (
    select a.rrenja, min(a.emri) emri, max(a.cmimi) cmimi, count(*) nr, min(a.grupi_auto) grupi_auto, min(a.grupi) grupi,
           (select f.rruga from artikujt_fotot f where f.artikulli_id = any (array_agg(a.prodata_id)) order by f.krijuar desc limit 1) foto,
           string_agg(a.kodi, ' ') kodet
    from a group by a.rrenja
  ), rf as (
    select r.*, o.origjina from r left join artikujt_origjina o on o.rrenja = r.rrenja
    where (p_filtri is null or (p_filtri = 'pa_caktuar' and o.origjina is null and r.grupi_auto = 'turqi_kine') or (p_filtri <> 'pa_caktuar' and r.grupi = p_filtri))
      and (p_kerko is null or btrim(p_kerko) = '' or position(lower(btrim(p_kerko)) in lower(coalesce(r.emri, '') || ' ' || r.kodet)) > 0)
  ), n as (
    select row_number() over (order by (rf.foto is null), rf.rrenja) rendi, count(*) over () gjithsej, rf.* from rf
  )
  select n.rendi, n.gjithsej, n.rrenja, n.emri, n.cmimi, n.nr, n.foto, n.grupi_auto, n.origjina from n
  where n.rendi > coalesce(p_offset, 0) and n.rendi <= coalesce(p_offset, 0) + least(greatest(coalesce(p_limit, 40), 1), 200)
  order by n.rendi
$$;

revoke all on function public.patron_grupet() from public, anon;
revoke all on function public.patron_artikujt_grupi(text, text, text, boolean, integer, integer, integer) from public, anon;
revoke all on function public.origjina_lista(text, text, integer, integer) from public, anon;
grant execute on function public.patron_grupet() to authenticated;
grant execute on function public.patron_artikujt_grupi(text, text, text, boolean, integer, integer, integer) to authenticated;
grant execute on function public.origjina_lista(text, text, integer, integer) to authenticated;
