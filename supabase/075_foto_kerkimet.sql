-- 075 (30.11.2026): "Kërko me foto" në telefona që s'e lëvizin dot modelin (p.sh. iPhone me iOS < 16.4: pa WebAssembly SIMD).
-- Telefoni fut këtu foton e zvogëluar (480 px, base64); ura e fotove në PC (ura/ura_fotot.js) llogarit gjurmën brenda pak sekondash,
-- e shkruan te "vektori" dhe e fshin foton. Telefoni pastaj thërret gjej_sipas_fotos si zakonisht. Asgjë s'del jashtë Supabase-it tonë.
create table if not exists public.foto_kerkimet (
  id uuid primary key default gen_random_uuid(),
  krijuar_nga uuid not null default auth.uid(),
  foto text check (foto is null or length(foto) < 2000000),
  statusi text not null default 'ne_pritje' check (statusi in ('ne_pritje', 'kryer', 'gabim')),
  vektori text,
  gabimi text,
  krijuar timestamptz not null default now(),
  kryer timestamptz
);
create index if not exists foto_kerkimet_pritje on public.foto_kerkimet (krijuar) where statusi = 'ne_pritje';
alter table public.foto_kerkimet enable row level security;

drop policy if exists foto_kerkimet_shto on public.foto_kerkimet;
create policy foto_kerkimet_shto on public.foto_kerkimet for insert to authenticated
  with check (krijuar_nga = auth.uid() and statusi = 'ne_pritje' and vektori is null and (select prodata_lejuar()));
drop policy if exists foto_kerkimet_lexo on public.foto_kerkimet;
create policy foto_kerkimet_lexo on public.foto_kerkimet for select to authenticated
  using (krijuar_nga = auth.uid());
revoke all on public.foto_kerkimet from anon;
grant select, insert on public.foto_kerkimet to authenticated;
