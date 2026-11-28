-- 071 (28.11.2026): "Gjej artikullin" tregon NJË kartë për çdo kod rrënjë (p.sh. B-0000204 Saten rus),
-- me listën e ngjyrave poshtë (/3, /4, /5 …): foto, sasia dhe të shiturat për secilën. Kërkesë e Aguronit.
-- Filtrat (grupi, nëngrupi, ngjyra, teksti) zgjedhin rrënjët që kanë të paktën një ngjyrë që përputhet;
-- ngjyrat që përputhen dalin të parat (perputhet = true).
create or replace function public.patron_artikujt_rrenje(p_kerko text default null, p_grupi text default null, p_nengrupi text default null,
  p_vetem_foto boolean default false, p_limit integer default 30, p_offset integer default 0, p_ngjyra integer default null)
returns table(rendi bigint, gjithsej bigint, rrenja text, emri text, cmimi_min numeric, cmimi_max numeric, njesia text, grupi text,
  sasia numeric, shitur numeric, foto text, foto_prodata_id text, nr_ngjyrave bigint, ngjyrat jsonb)
language sql stable security definer set search_path to 'public' as $$
  with st as (
    select s.prodata_artikull_id id, sum(s.sasia) sasia from prodata_stoku s where s.magazina = '002' group by 1
  ), ft as (
    select distinct on (f.artikulli_id) f.artikulli_id id, f.rruga, f.krijuar, count(*) over (partition by f.artikulli_id) n,
           string_agg(coalesce(f.kodi_foto, ''), ' ') over (partition by f.artikulli_id) kodet_foto
    from artikujt_fotot f where f.artikulli_id is not null order by f.artikulli_id, f.krijuar desc
  ), sh as (
    select r.artikulli_id id, sum(r.sasia) sasia from prodata_shitjet_rreshtat r where r.magazina = '002' group by 1
  ), g as (
    select a.prodata_id, a.kodi, a.barkodi, a.emri, a.njesia, a.cmimi, a.grupi, a.rrenja, a.ngjyra,
           coalesce(st.sasia, 0) sasia, coalesce(sh.sasia, 0) shitur, ft.rruga foto, ft.krijuar fk, coalesce(ft.n, 0) nr_foto,
           (p_grupi is null or a.grupi = p_grupi) and (p_nengrupi is null or a.nengrupi = p_nengrupi) and (p_ngjyra is null or a.ngjyra = p_ngjyra)
             and (p_kerko is null or btrim(p_kerko) = '' or position(lower(btrim(p_kerko)) in lower(coalesce(a.emri, '') || ' ' || coalesce(a.kodi, '') || ' ' || coalesce(a.barkodi, '') || ' ' || coalesce(ft.kodet_foto, ''))) > 0) perputhet
    from patron_artikujt_galeria() a left join st on st.id = a.prodata_id left join ft on ft.id = a.prodata_id left join sh on sh.id = a.prodata_id
  ), r as (
    select g.rrenja,
           (array_agg(g.emri order by g.perputhet desc, g.ngjyra nulls first, g.kodi))[1] emri,
           min(g.cmimi) filter (where g.cmimi > 0) cmimi_min, max(g.cmimi) cmimi_max,
           (array_agg(g.njesia order by g.perputhet desc))[1] njesia,
           (array_agg(g.grupi order by g.perputhet desc))[1] grupi,
           sum(g.sasia) sasia, sum(g.shitur) shitur,
           (array_agg(g.foto order by g.perputhet desc, (g.foto is null), g.fk desc) filter (where g.foto is not null))[1] foto,
           (array_agg(g.prodata_id order by g.perputhet desc, (g.foto is null), g.fk desc) filter (where g.foto is not null))[1] foto_prodata_id,
           max(g.fk) fk, count(*) nr_ngjyrave,
           jsonb_agg(jsonb_build_object('prodata_id', g.prodata_id, 'kodi', g.kodi, 'barkodi', g.barkodi, 'ngjyra', g.ngjyra, 'sasia', g.sasia,
             'shitur', g.shitur, 'njesia', g.njesia, 'cmimi', g.cmimi, 'foto', g.foto, 'nr_foto', g.nr_foto, 'perputhet', g.perputhet)
             order by g.perputhet desc, g.ngjyra nulls first, g.kodi) ngjyrat
    from g group by g.rrenja
    having bool_or(g.perputhet) and (not p_vetem_foto or bool_or(g.foto is not null))
  ), n as (
    select row_number() over (order by (r.foto is null), r.fk desc nulls last, r.emri, r.rrenja) rendi, count(*) over () gjithsej, r.* from r
  )
  select n.rendi, n.gjithsej, n.rrenja, n.emri, n.cmimi_min, n.cmimi_max, n.njesia, n.grupi, n.sasia, n.shitur, n.foto, n.foto_prodata_id, n.nr_ngjyrave, n.ngjyrat
  from n where n.rendi > coalesce(p_offset, 0) and n.rendi <= coalesce(p_offset, 0) + least(greatest(coalesce(p_limit, 30), 1), 200)
  order by n.rendi
$$;
revoke all on function public.patron_artikujt_rrenje(text, text, text, boolean, integer, integer, integer) from public, anon;
grant execute on function public.patron_artikujt_rrenje(text, text, text, boolean, integer, integer, integer) to authenticated;

-- numri i kodeve rrënjë për çdo grup (butonat lart numërojnë produkte, jo ngjyra)
drop function if exists public.patron_grupet();
create or replace function public.patron_grupet()
returns table(grupi text, nengrupi text, nr bigint, me_foto bigint, nr_kode bigint)
language sql stable security definer set search_path to 'public' as $$
  with ft as (select distinct f.artikulli_id id from artikujt_fotot f where f.artikulli_id is not null)
  select a.grupi, a.nengrupi, count(*), count(ft.id), count(distinct a.rrenja) from patron_artikujt_galeria() a left join ft on ft.id = a.prodata_id group by 1, 2
$$;
revoke all on function public.patron_grupet() from public, anon;
grant execute on function public.patron_grupet() to authenticated;
