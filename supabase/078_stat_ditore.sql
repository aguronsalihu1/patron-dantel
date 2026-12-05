-- 078 (05.12.2026): grafet te 🧵 Produktet (Aguroni: "si te Shitje fizike") — shitjet për ditë dhe për pikë (magazinë),
-- me të njëjtin burim si stat_produktet (Pro-Data + shitjet e aplikacionit para 23:00, 077). Vetëm lexim.
create or replace function public.stat_ditore(p_prej date, p_deri date, p_magazina text default null, p_magazinat text[] default null)
returns table(data date, magazina text, vlera numeric, sasia numeric, kliente bigint, produkte bigint)
language sql stable as $$
  select r.data, r.magazina, sum(r.vlera), sum(r.sasia), count(distinct r.klienti_id), count(distinct r.artikulli_id)
  from shitjet_rreshtat_me_app(p_prej, p_deri) r
  where (p_magazina is null or r.magazina = p_magazina) and (p_magazinat is null or r.magazina = any(p_magazinat)) and prodata_roli() in ('admin','arka')
    and (prodata_roli() = 'admin' or r.magazina = '002')
  group by 1, 2
$$;
revoke all on function public.stat_ditore(date, date, text, text[]) from public, anon;
grant execute on function public.stat_ditore(date, date, text, text[]) to authenticated;
