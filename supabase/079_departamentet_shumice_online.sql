-- 079 (06.12.2026): Klientët dukeshin "të përzier" (p.sh. MC139 blen te magazina 010, jo te Patron Dantel).
-- Vendimi i Aguronit: magazina 010 "Departmenti Wholesale" = departament i veçantë "Shitje me shumicë e fustanave";
-- magazina 005 "Departamenti Online" = departament i veçantë. Më parë s'i përkisnin asnjë departamenti.
insert into public.prodata_pikat (kodi, emri, renditja, magazinat) values
  ('shumice', 'Shitje me shumicë e fustanave', 5, '[{"db": "MINNA SH.P.K.", "mag": "010"}]'::jsonb),
  ('online', 'Departamenti Online', 6, '[{"db": "MINNA SH.P.K.", "mag": "005"}]'::jsonb)
on conflict (kodi) do nothing;

-- Klientët: edhe magazinat ku ka blerë çdo klient (që faqja të tregojë departamentin e tij)
drop function if exists public.stat_klientet(date, date, text[]);
create function public.stat_klientet(p_prej date, p_deri date, p_magazinat text[] default null)
returns table(klienti text, kodi text, emri text, telefoni text, qyteti text, burimi text, fatura bigint, vlera numeric, artikuj bigint,
  e_para date, e_fundit date, magazinat text[], kategoria text, sugjerim text)
language sql stable as $$
  with pd as (
    select 'pd:' || r.klienti_id as klienti, k.kodi, k.emri, k.telefoni, k.qyteti, 'Pro-Data'::text as burimi,
           sum(r.fatura)::bigint as fatura, sum(r.vlera) as vlera, count(distinct r.artikulli_id) as artikuj, min(r.data) as e_para, max(r.data) as e_fundit,
           array_agg(distinct r.magazina) as magazinat
    from prodata_shitjet_rreshtat r left join prodata_klientet k on k.prodata_id = r.klienti_id
    where r.data between p_prej and p_deri and not klient_pa_emer(k.kodi) and (prodata_roli() = 'admin' or r.magazina = '002') and (p_magazinat is null or r.magazina = any(p_magazinat))
    group by r.klienti_id, k.kodi, k.emri, k.telefoni, k.qyteti
  ), onl_f as (   -- një rresht për faturë (më parë totali numërohej një herë për çdo rresht artikulli)
    select f.*, regexp_replace(f.klienti_telefoni, '\D', '', 'g') as tel from app_faturat f
    where f.kanali = 'online' and f.statusi <> 'anuluar' and coalesce(f.klienti_telefoni,'') <> '' and f.krijuar::date between p_prej and p_deri and (p_magazinat is null or f.magazina = any(p_magazinat))
  ), onl as (
    select 'tel:' || f.tel as klienti, null::text as kodi,
           max(trim(coalesce(f.klienti_emri,'') || ' ' || coalesce(f.klienti_mbiemri,''))) as emri, max(f.klienti_telefoni) as telefoni,
           max(f.qyteti) as qyteti, 'Online'::text as burimi, count(*)::bigint as fatura, sum(f.totali) as vlera,
           (select count(distinct r->>'kodi') from onl_f g cross join jsonb_array_elements(g.rreshtat) r where g.tel = f.tel) as artikuj,
           min(f.krijuar::date) as e_para, max(f.krijuar::date) as e_fundit, array_agg(distinct f.magazina) as magazinat
    from onl_f f group by f.tel
  ), te_gjitha as (select * from pd union all select * from onl)
  select t.klienti, t.kodi, t.emri, t.telefoni, t.qyteti, t.burimi, t.fatura, t.vlera, t.artikuj, t.e_para, t.e_fundit, t.magazinat, kk.kategoria,
         case when t.fatura >= 4 or t.vlera >= 800 then 'profesioniste' else 'klient' end as sugjerim
  from te_gjitha t left join klientet_kategoria kk on kk.klienti = t.klienti
  where prodata_roli() in ('admin','arka')
$$;
revoke all on function public.stat_klientet(date, date, text[]) from public, anon;
grant execute on function public.stat_klientet(date, date, text[]) to authenticated;
