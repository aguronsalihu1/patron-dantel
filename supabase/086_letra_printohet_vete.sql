-- 086 (16.12.2026, Aguroni): letra e Tel-Post-it printohet vetë te printeri A4 i arkës sapo roboti i Tel-Post-it ta marrë.
-- Tel-Post e shfaq porosinë te lista e vet me disa minuta vonesë (1113: 38 min, 1117: 7 min), kështu që shitësja s'ka pse të presë te faqja.
-- Vetëm për porositë e fundit (48 orë), që një letër e vjetër e marrë vonë të mos printohet papritur.
-- Një gabim këtu nuk duhet ta ndalë ruajtjen e letrës: prandaj exception → vetëm paralajmërim.
create or replace function public.letra_printo_vete() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.telposta_letra is not null and old.telposta_letra is null and new.krijuar > now() - interval '48 hours' then
    begin
      insert into printimet (krijuar_nga, krijuar_emri, printeri, titulli, html)
      values (new.regjistruar_nga, coalesce(new.shitesja_emri, 'Roboti i Tel-Post-it'), 'arka-a4',
              'Letra Tel-Post ' || new.nr, json_build_object('pdf', new.telposta_letra)::text);
    exception when others then
      raise warning 'letra_printo_vete %: %', new.nr, sqlerrm;
    end;
  end if;
  return new;
end $$;

drop trigger if exists app_faturat_letra_printo on public.app_faturat;
create trigger app_faturat_letra_printo after update of telposta_letra on public.app_faturat
  for each row execute function public.letra_printo_vete();
