-- 087 (18.12.2026, Aguroni: "rregulloje vet te gjithen pa mua"): Super Admini ndryshon artikullin nga sistemi ynë
-- (emri, çmimi me pakicë, barkodi, aktiv/jo aktiv) → komanda 'ndrysho_artikull' te prodata_komandat, vetëm roli admin.
-- Ura e kontrollon sërish rolin (kerkuesiAdmin) dhe që artikulli s'është ndryshuar ndërkohë në Pro-Data.
drop policy if exists shtim_te_lejuarit on public.prodata_komandat;
create policy shtim_te_lejuarit on public.prodata_komandat for insert with check (
  (select prodata_lejuar()) and statusi = 'ne_pritje' and krijuar_nga = (select auth.uid())
  and (
    ((select prodata_roli()) <> 'levizje'
      and (lloji = any (array['transfer', 'porosi_shitje', 'hyrje', 'dalje', 'shpenzim'])
        or (lloji = any (array['fshi_mall', 'ndrysho_porosi', 'anulo_porosi', 'shitje_nga_porosia', 'ndrysho_artikull'])
            and (select prodata_roli()) = 'admin')))
    or ((select prodata_roli()) = 'levizje' and lloji = 'transfer' and payload ->> 'burimi' = 'tablet'
      and ('002' = payload ->> 'nga' or '002' = payload ->> 'te') and payload ->> 'nga' <> payload ->> 'te')
  )
);

-- lloji i ri lejohet edhe nga kufizimi i tabelës
alter table public.prodata_komandat drop constraint prodata_komandat_lloji_check;
alter table public.prodata_komandat add constraint prodata_komandat_lloji_check check (lloji = any (array['artikull','cmim','klient','transfer','hyrje','dalje','shpenzim','porosi_shitje','porosi_blerje','inventar','shitje','fature','fshi_mall','ndrysho_porosi','anulo_porosi','shitje_nga_porosia','ndrysho_artikull']));
