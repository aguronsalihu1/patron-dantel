-- 072 (28.11.2026): korrigjimi i një shitjeje të regjistruar në Pro-Data. Vendimi i Aguronit: vetëm Super Admini;
-- ura mund ta ndryshojë ose ta fshijë VETËM porosinë që e ka krijuar vetë, dhe vetëm kur është ende e hapur
-- (pa u kthyer në shitje me kupon fiskal). Pas kuponit: korrigjohet vetëm në Pro-Data (kthim / notë krediti).
--   ndrysho_porosi { fatura_id, porosia_nr, celesi_origjinal, klienti_kodi, komenti, rreshtat, ndryshimet }
--   anulo_porosi   { fatura_id, porosia_nr, celesi_origjinal, arsyeja }
alter table public.app_faturat
  add column if not exists historiku jsonb not null default '[]'::jsonb,   -- versionet e mëparshme (rreshtat, totali, pagesa…) para çdo ndryshimi
  add column if not exists ndryshuar_koha timestamptz,
  add column if not exists ndryshuar_nga uuid,
  add column if not exists anuluar_koha timestamptz,
  add column if not exists anuluar_nga uuid,
  add column if not exists anulimi_arsyeja text;

alter table public.prodata_komandat drop constraint if exists prodata_komandat_lloji_check;
alter table public.prodata_komandat add constraint prodata_komandat_lloji_check check (lloji = any (array['artikull', 'cmim', 'klient', 'transfer', 'hyrje', 'dalje',
  'shpenzim', 'porosi_shitje', 'porosi_blerje', 'inventar', 'shitje', 'fature', 'fshi_mall', 'ndrysho_porosi', 'anulo_porosi']));
drop policy if exists shtim_te_lejuarit on public.prodata_komandat;
create policy shtim_te_lejuarit on public.prodata_komandat for insert to authenticated with check (
  (select public.prodata_lejuar()) and statusi = 'ne_pritje' and krijuar_nga = (select auth.uid())
  and (lloji = any (array['transfer', 'porosi_shitje', 'hyrje', 'dalje', 'shpenzim'])
       or (lloji = any (array['fshi_mall', 'ndrysho_porosi', 'anulo_porosi']) and (select public.prodata_roli()) = 'admin')));
