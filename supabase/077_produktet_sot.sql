-- 077 (05.12.2026): 🧵 Produktet — "Sot / Kjo javë / Ky muaj / Ky vit" (kërkesë e Aguronit).
-- Shitjet e aplikacionit hyjnë në Pro-Data si shitje vetëm në 23:00 (porosia → shitje, 073). Deri atëherë mungonin te statistikat:
-- tani numërohen edhe faturat e regjistruara të aplikacionit që ende s'janë kthyer në shitje (shitja_nr bosh). Pasi kthehen,
-- dalin nga prodata_shitjet_rreshtat (pa u numëruar dy herë). Vlera me TVSH dhe pas zbritjes, si te Pro-Data.
create or replace function public.shitjet_rreshtat_me_app(p_prej date, p_deri date)
returns table(data date, magazina text, klienti_id text, artikulli_id text, sasia numeric, vlera numeric, fatura integer)
language sql stable as $$
  select r.data, r.magazina, r.klienti_id, r.artikulli_id, r.sasia, r.vlera, r.fatura
  from prodata_shitjet_rreshtat r where r.data between p_prej and p_deri
  union all
  -- 077b: vlera e rreshtave shpërndahet sipas totalit të faturës (rrumbullakimi si te Pro-Data; prova 14.11–4.12: 4016,31 = 4016,31)
  select x.data, x.magazina, x.klienti_id, x.artikulli_id, x.sasia,
    round(case when sum(x.v) over (partition by x.id) > 0 then x.v * x.totali / sum(x.v) over (partition by x.id) else x.v end, 2), 1
  from (
    select f.id, f.totali, (f.krijuar at time zone 'Europe/Belgrade')::date data, f.magazina,
      coalesce('app:' || nullif(f.klienti_kodi, ''), 'app:qytetar') klienti_id,
      rr->>'prodata_id' artikulli_id, (rr->>'sasia')::numeric sasia,
      (rr->>'cmimi')::numeric * (rr->>'sasia')::numeric * (1 - coalesce((rr->>'zbritja_ef_p')::numeric, (rr->>'zbritja_p')::numeric, 0) / 100) v
    from app_faturat f cross join jsonb_array_elements(f.rreshtat) rr
    where f.statusi = 'regjistruar' and f.shitja_nr is null and f.krijuar >= p_prej::timestamp - interval '1 day'
  ) x
  where x.data between p_prej and p_deri and x.artikulli_id is not null
$$;

create or replace function public.stat_produktet(p_prej date, p_deri date, p_magazina text default null, p_magazinat text[] default null)
returns table(artikulli_id text, kodi text, emri text, kategoria text, sasia numeric, vlera numeric, fatura bigint, kliente bigint)
language sql stable as $$
  select r.artikulli_id, a.kodi, a.emri, kategoria_produktit(coalesce(a.emri,'')), sum(r.sasia), sum(r.vlera), sum(r.fatura)::bigint, count(distinct r.klienti_id)
  from shitjet_rreshtat_me_app(p_prej, p_deri) r left join prodata_artikujt a on a.prodata_id = r.artikulli_id
  where (p_magazina is null or r.magazina = p_magazina) and (p_magazinat is null or r.magazina = any(p_magazinat)) and prodata_roli() in ('admin','arka')
    and (prodata_roli() = 'admin' or r.magazina = '002')
  group by r.artikulli_id, a.kodi, a.emri
$$;

create or replace function public.stat_kategorite_mujore(p_prej date, p_deri date, p_magazina text default null, p_magazinat text[] default null)
returns table(muaji text, kategoria text, vlera numeric, sasia numeric)
language sql stable as $$
  select to_char(r.data, 'YYYY-MM'), kategoria_produktit(coalesce(a.emri,'')), sum(r.vlera), sum(r.sasia)
  from shitjet_rreshtat_me_app(p_prej, p_deri) r left join prodata_artikujt a on a.prodata_id = r.artikulli_id
  where (p_magazina is null or r.magazina = p_magazina) and (p_magazinat is null or r.magazina = any(p_magazinat)) and prodata_roli() in ('admin','arka')
    and (prodata_roli() = 'admin' or r.magazina = '002')
  group by 1, 2
$$;
revoke all on function public.shitjet_rreshtat_me_app(date, date) from public, anon;
grant execute on function public.shitjet_rreshtat_me_app(date, date) to authenticated;
