-- 069 (28.11.2026): "Gjej artikullin" i grupuar sipas origjinës dhe llojit (kërkesë e Aguronit).
-- Rregullat (Aguroni, 28.11.2026):
--   kodet e reja: T…/AT… = Turqi, C…/CA… = Kinë, I… = Indi; BT/CB/IB/B-/BZH = Materiale bazike (pa origjinë)
--   kodet e vjetra: A-… = Kinë (aksesorë); B-… = Materiale bazike; të tjerat (00…, 90…, …):
--     çmimi > 99 € = Indi, deri 99 € = "Turqi ose Kinë" (s'dallohen nga kodi)
--   Cope… = Copa të fundit. PAKOD-… (produkt pa kod) s'del në galeri.
create or replace function public.grupi_artikullit(kodi text, emri text, cmimi numeric)
returns text language sql immutable as $$
  select case
    when kodi ~* '^(BT|CB|IB|BZH|B-)' then 'bazike'
    when kodi ~* '^(T\d|AT)' then 'turqi'
    when kodi ~* '^(C\d|CA)' then 'kine'
    when kodi ~* '^I\d' then 'indi'
    when kodi ~* '^(cope|copë)' then 'copa'
    when kodi ~* '^A(-|\d)' then 'kine'
    when coalesce(emri, '') ~* '^\s*(saten|organt|zhorzh|knit|tyl\s+knit|tyl\s+i\s+but|gome?\M|krep|taft|mikado|shtof|ostar|astar|likra|lycra)' then 'bazike'
    when coalesce(emri, '') ~* '^\s*cop[eë]\M' then 'copa'
    -- çmimi: ai i Pro-Data-s; nëse është 0, ai brenda kodit (5 shifrat e rrënjës + 0 + çmimi: 901050139/10 = 139 €)
    when kodi ~* '^([0-9]|O|K-)' then case when coalesce(nullif(cmimi, 0), substring(kodi from '^\d{5}0(\d{1,4})(?:/|$)')::numeric, 0) > 99 then 'indi' else 'turqi_kine' end
    else 'tjera' end
$$;

create or replace function public.nengrupi_artikullit(kodi text, emri text, cmimi numeric)
returns text language sql immutable as $$
  select case when public.grupi_artikullit(kodi, emri, cmimi) = 'bazike' then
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

-- Numri i artikujve për çdo grup / nëngrup (i njëjti grup artikujsh si galeria)
create or replace function public.patron_grupet()
returns table(grupi text, nengrupi text, nr bigint, me_foto bigint)
language sql stable security definer set search_path to 'public' as $$
  with st as (
    select s.prodata_artikull_id id, sum(s.sasia) sasia from prodata_stoku s where s.magazina = '002' group by 1
  ), baza as (
    select id from st where sasia > 0
    union select r.artikulli_id from regjistrimet_mallit r where r.artikulli_id is not null and r.statusi = 'kryer' and coalesce(r.magazina, '002') = '002'
    union select f.artikulli_id from artikujt_fotot f where f.artikulli_id is not null
  ), ft as (select distinct f.artikulli_id id from artikujt_fotot f where f.artikulli_id is not null)
  select grupi_artikullit(x.kodi, x.emri, x.cmimi), nengrupi_artikullit(x.kodi, x.emri, x.cmimi), count(*), count(ft.id)
  from prodata_artikujt x join baza on baza.id = x.prodata_id left join ft on ft.id = x.prodata_id
  where coalesce(x.aktiv, true) and coalesce(x.kodi, '') !~* '^PAKOD' and (select prodata_lejuar())
  group by 1, 2
$$;

-- Galeria me filtrat e rinj (patron_artikujt_faqe e vjetër mbetet për faqet e hapura para përditësimit)
create or replace function public.patron_artikujt_grupi(p_kerko text default null, p_grupi text default null, p_nengrupi text default null,
  p_vetem_foto boolean default false, p_limit integer default 40, p_offset integer default 0)
returns table(rendi bigint, gjithsej bigint, prodata_id text, kodi text, barkodi text, emri text, njesia text, cmimi numeric, grupi text, nengrupi text,
  sasia numeric, foto text, nr_foto bigint, shitur numeric, e_fundit date)
language sql stable security definer set search_path to 'public' as $$
  with st as (
    select s.prodata_artikull_id id, sum(s.sasia) sasia from prodata_stoku s where s.magazina = '002' group by 1
  ), baza as (
    select id from st where sasia > 0
    union select r.artikulli_id from regjistrimet_mallit r where r.artikulli_id is not null and r.statusi = 'kryer' and coalesce(r.magazina, '002') = '002'
    union select f.artikulli_id from artikujt_fotot f where f.artikulli_id is not null
  ), a as (
    select x.prodata_id, x.kodi, x.barkodi, x.emri, x.njesia, x.cmimi,
           grupi_artikullit(x.kodi, x.emri, x.cmimi) grupi, nengrupi_artikullit(x.kodi, x.emri, x.cmimi) nengrupi
    from prodata_artikujt x join baza on baza.id = x.prodata_id
    where coalesce(x.aktiv, true) and coalesce(x.kodi, '') !~* '^PAKOD' and (select prodata_lejuar())
  ), af as (
    select * from a where (p_grupi is null or a.grupi = p_grupi) and (p_nengrupi is null or a.nengrupi = p_nengrupi)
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

revoke all on function public.patron_grupet() from public, anon;
revoke all on function public.patron_artikujt_grupi(text, text, text, boolean, integer, integer) from public, anon;
grant execute on function public.patron_grupet() to authenticated;
grant execute on function public.patron_artikujt_grupi(text, text, text, boolean, integer, integer) to authenticated;
