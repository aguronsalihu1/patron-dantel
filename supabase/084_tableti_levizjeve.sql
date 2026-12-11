-- 084 (10.12.2026, Aguroni): tableti i lëvizjeve interne te Patroni.
-- Departamentet marrin mall nga Patroni (002 → departamenti) dhe e kthejnë (departamenti → 002); shkruajnë emrin e personit.
-- Roli i ri 'levizje': llogari e veçantë vetëm për tabletin. Mund të krijojë VETËM transfere me burimi 'tablet' që përfshijnë 002.

alter table prodata_perdoruesit drop constraint prodata_perdoruesit_roli_check;
alter table prodata_perdoruesit add constraint prodata_perdoruesit_roli_check
  check (roli = any (array['admin','arka','shitese_online','shitese_fizike','depo','hr','levizje']));

drop policy shtim_te_lejuarit on prodata_komandat;
create policy shtim_te_lejuarit on prodata_komandat for insert to public with check (
  (select prodata_lejuar()) and statusi = 'ne_pritje' and krijuar_nga = (select auth.uid())
  and (
    ((select prodata_roli()) <> 'levizje' and (
      lloji = any (array['transfer','porosi_shitje','hyrje','dalje','shpenzim'])
      or (lloji = any (array['fshi_mall','ndrysho_porosi','anulo_porosi','shitje_nga_porosia']) and (select prodata_roli()) = 'admin')))
    or ((select prodata_roli()) = 'levizje' and lloji = 'transfer' and payload->>'burimi' = 'tablet'
        and '002' in (payload->>'nga', payload->>'te') and payload->>'nga' <> payload->>'te')
  ));

-- tableti nuk krijon fatura dhe shpenzime
drop policy krijim on app_faturat;
create policy krijim on app_faturat for insert to public with check (
  prodata_lejuar() and prodata_roli() <> 'levizje' and shitesja_id = auth.uid() and statusi = any (array['hapur','ne_arke']));
drop policy krijim on app_shpenzimet;
create policy krijim on app_shpenzimet for insert to public with check (
  (select prodata_lejuar()) and (select prodata_roli()) <> 'levizje' and krijuar_nga = (select auth.uid()) and anuluar = false);

-- Gjendja e tabletit: çfarë ka marrë secili departament dhe s'e ka kthyer ende, lëvizjet e fundit, emrat e njohur.
create or replace function tablet_gjendja()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare r jsonb;
begin
  if coalesce(prodata_roli(), '') not in ('admin', 'levizje') then raise exception 'Vetëm tableti i lëvizjeve ose Super Admini.'; end if;
  with k as (
    select c.krijuar, c.statusi, c.rezultati->>'prodata_nr' nr, c.payload p,
           case when c.payload->>'nga' = '002' then 'merr' else 'kthen' end tipi,
           case when c.payload->>'nga' = '002' then c.payload->>'te' else c.payload->>'nga' end dep
      from prodata_komandat c
     where c.lloji = 'transfer' and c.payload->>'burimi' = 'tablet' and c.statusi <> 'gabim'
  ), rr as (
    select k.dep, k.tipi, k.krijuar, k.p->>'personi' personi, (x->>'prodata_id')::bigint id, x->>'kodi' kodi, x->>'emri' emri, x->>'njesia' njesia, (x->>'sasia')::numeric sasia
      from k cross join jsonb_array_elements(k.p->'rreshtat') x
  ), b as (
    select dep, id, max(kodi) kodi, max(emri) emri, max(njesia) njesia,
           sum(case when tipi = 'merr' then sasia else -sasia end) mbetet,
           (array_agg(personi order by krijuar desc) filter (where tipi = 'merr'))[1] personi,
           max(krijuar) filter (where tipi = 'merr') marre
      from rr group by dep, id
  )
  select jsonb_build_object(
    'borxhet', coalesce((select jsonb_agg(jsonb_build_object('dep', dep, 'id', id, 'kodi', kodi, 'emri', emri, 'njesia', njesia,
                 'sasia', round(mbetet, 3), 'personi', personi, 'marre', marre) order by dep, marre desc) from b where mbetet > 0.0005), '[]'),
    'fundit', coalesce((select jsonb_agg(x order by x->>'krijuar' desc) from (
                 select jsonb_build_object('krijuar', krijuar, 'statusi', statusi, 'nr', nr, 'tipi', tipi, 'dep', dep, 'personi', p->>'personi',
                   'artikuj', jsonb_array_length(p->'rreshtat'), 'rreshtat', p->'rreshtat') x
                   from k order by krijuar desc limit 40) t), '[]'),
    'emrat', coalesce((select jsonb_object_agg(dep, emrat) from (
                 select dep, jsonb_agg(personi order by n desc) emrat from (
                   select k.dep, trim(k.p->>'personi') personi, count(*) n from k
                    where coalesce(trim(k.p->>'personi'), '') <> '' and k.krijuar > now() - interval '120 days'
                    group by 1, 2) e group by dep) t), '{}'))
  into r;
  return r;
end $$;
revoke all on function tablet_gjendja() from public, anon;
grant execute on function tablet_gjendja() to authenticated;
-- Edge function ura-perdoruesit v4: roli 'levizje' në listën e roleve.