-- 092 (23.12.2026, aprovuar nga Aguroni): numri i porosisë së Pro-Data ruhet te fatura nga databaza, jo nga faqja.
-- Më parë e shkruante faqja vetëm nëse ura përgjigjej sa ishte hapur; kur serveri ra (22.12), faturat 1165 dhe 1166
-- mbetën pa porosia_nr, prandaj mbyllja e 23:00 i kaloi dhe butonat ✏️ / 🗑️ nuk dilnin.
create or replace function public.porosia_nr_nga_komanda() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update app_faturat set porosia_nr = new.rezultati->>'prodata_nr'
   where nr = substring(new.celesi_unik from '^PD-F([0-9]{1,9})$')::bigint
     and porosia_nr is null and shitja_nr is null;
  return new;
end $$;
revoke all on function public.porosia_nr_nga_komanda() from public, anon, authenticated;

drop trigger if exists porosia_nr_nga_komanda on public.prodata_komandat;
create trigger porosia_nr_nga_komanda after update of statusi on public.prodata_komandat
  for each row when (new.lloji = 'porosi_shitje' and new.statusi = 'kryer' and old.statusi is distinct from 'kryer'
                     and new.celesi_unik ~ '^PD-F[0-9]{1,9}$' and coalesce(new.rezultati->>'prodata_nr', '') <> '')
  execute function public.porosia_nr_nga_komanda();

-- Faturat që kanë mbetur pa numër, megjithëse komanda e tyre u krye (1165, 1166)
update public.app_faturat f set porosia_nr = k.rezultati->>'prodata_nr'
  from public.prodata_komandat k
 where k.celesi_unik = 'PD-F' || f.nr and k.lloji = 'porosi_shitje' and k.statusi = 'kryer' and coalesce(k.rezultati->>'prodata_nr', '') <> ''
   and f.statusi = 'regjistruar' and f.porosia_nr is null and f.shitja_nr is null and f.nr in (1165, 1166);
