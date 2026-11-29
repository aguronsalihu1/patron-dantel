-- 073 (28.11.2026): shitjet e Patron Dantelit regjistrohen në Pro-Data si SHITJE (SHV01 / SHE01), jo vetëm si porosi.
-- Kërkesë e Aguronit: kuponi fiskal jepet me dorë në arkën fiskale manuale; Pro-Data duhet ta ketë shitjen dhe stoku të ulet.
-- Ura e kthen porosinë e saj në shitje (si "porosi → shitje" i Pro-Data-s), pa kupon fiskal, me pagesën në arkë për shitjet fizike.
-- Kur: çdo mbrëmje (23:00, ora e serverit) për shitjet e ditës, që Super Admini të mund t'i korrigjojë gjatë ditës; ose me butonin e Super Adminit.
alter table public.app_faturat
  add column if not exists shitja_nr text,          -- p.sh. 26-SHV01-002-2877
  add column if not exists shitja_pagesa_nr text,   -- p.sh. 26-PGH01-002-806 (vetëm shitjet fizike)
  add column if not exists shitja_koha timestamptz;

alter table public.prodata_komandat drop constraint if exists prodata_komandat_lloji_check;
alter table public.prodata_komandat add constraint prodata_komandat_lloji_check check (lloji = any (array['artikull', 'cmim', 'klient', 'transfer', 'hyrje', 'dalje',
  'shpenzim', 'porosi_shitje', 'porosi_blerje', 'inventar', 'shitje', 'fature', 'fshi_mall', 'ndrysho_porosi', 'anulo_porosi', 'shitje_nga_porosia']));
drop policy if exists shtim_te_lejuarit on public.prodata_komandat;
create policy shtim_te_lejuarit on public.prodata_komandat for insert to authenticated with check (
  (select public.prodata_lejuar()) and statusi = 'ne_pritje' and krijuar_nga = (select auth.uid())
  and (lloji = any (array['transfer', 'porosi_shitje', 'hyrje', 'dalje', 'shpenzim'])
       or (lloji = any (array['fshi_mall', 'ndrysho_porosi', 'anulo_porosi', 'shitje_nga_porosia']) and (select public.prodata_roli()) = 'admin')));
