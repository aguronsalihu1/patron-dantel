-- 088 (18.12.2026, Aguroni): shitësja te "Gjej artikullin" dërgon etiketën për printim → faqja Etiketat (depoja / Super Admini)
-- sheh kërkesat e sotme, kush i dërgoi, i printon (edhe disa njëherësh, me kopje) dhe i përfundon.
create table if not exists public.etiketat_kerkesat (
  id bigint generated always as identity primary key,
  prodata_id text not null,
  kodi text not null,
  barkodi text,
  emri text,
  cmimi numeric,
  kopje int not null default 1 check (kopje between 1 and 50),
  shenim text check (char_length(shenim) <= 200),
  statusi text not null default 'ne_pritje' check (statusi in ('ne_pritje', 'printuar', 'anuluar')),
  krijuar timestamptz not null default now(),
  krijuar_nga uuid not null default auth.uid(),
  krijuar_emri text,
  perfunduar timestamptz,
  perfunduar_emri text
);
create index if not exists etiketat_kerkesat_statusi on public.etiketat_kerkesat (statusi, krijuar);
alter table public.etiketat_kerkesat enable row level security;

drop policy if exists ek_lexim on public.etiketat_kerkesat;
create policy ek_lexim on public.etiketat_kerkesat for select to authenticated using ((select prodata_lejuar()));
drop policy if exists ek_shtim on public.etiketat_kerkesat;
create policy ek_shtim on public.etiketat_kerkesat for insert to authenticated
  with check ((select prodata_lejuar()) and krijuar_nga = (select auth.uid()) and statusi = 'ne_pritje' and perfunduar is null);
-- përfundimi / anulimi: depoja dhe Super Admini (ata që kanë faqen Etiketat); shitësja anulon vetëm të veten
drop policy if exists ek_perfundim on public.etiketat_kerkesat;
create policy ek_perfundim on public.etiketat_kerkesat for update to authenticated
  using ((select prodata_lejuar()) and ((select prodata_roli()) in ('admin', 'depo') or krijuar_nga = (select auth.uid())))
  with check ((select prodata_roli()) in ('admin', 'depo') or (krijuar_nga = (select auth.uid()) and statusi in ('ne_pritje', 'anuluar')));

grant select, insert, update on public.etiketat_kerkesat to authenticated;
alter publication supabase_realtime add table public.etiketat_kerkesat;
