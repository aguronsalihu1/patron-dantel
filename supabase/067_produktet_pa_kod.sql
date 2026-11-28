-- 067: "⚡ Produkt pa kod" (Aguroni, 27.11.2026): shitja nuk pret regjistrimin e artikullit.
-- Te Pro-Data shitja shkon me artikullin e përgjithshëm PAKOD-M / PAKOD-COPE (krijuar nga ura me aprovimin e Aguronit),
-- me çmimin që shkruan shitësja. Këtu mbetet një rresht "për t'u regjistruar" me përshkrimin, foton, çmimin dhe sasinë,
-- që depoja / Super Admini ta regjistrojë artikullin e saktë kur s'ka klient.
create table if not exists public.produktet_pa_kod (
  id uuid primary key default gen_random_uuid(),
  krijuar timestamptz not null default now(),
  shitesja_id uuid not null default auth.uid(),
  shitesja_emri text,
  kanali text not null check (kanali in ('fizik', 'online')),
  magazina text,
  fatura_id uuid references public.app_faturat(id) on delete set null,
  fatura_nr bigint,
  pershkrimi text not null check (length(trim(pershkrimi)) > 0),
  njesia text not null default 'M' check (njesia in ('M', 'Copë')),
  cmimi numeric not null check (cmimi > 0),
  sasia numeric not null check (sasia > 0),
  foto text,
  statusi text not null default 'per_regjistrim' check (statusi in ('per_regjistrim', 'regjistruar', 'anuluar')),
  artikulli_id text,
  kodi text,
  perfundoi_emri text,
  perfunduar timestamptz
);
create index if not exists produktet_pa_kod_statusi on public.produktet_pa_kod (statusi, krijuar desc);
alter table public.produktet_pa_kod enable row level security;
drop policy if exists krijim on public.produktet_pa_kod;
create policy krijim on public.produktet_pa_kod for insert to authenticated
  with check ((select prodata_lejuar()) and shitesja_id = (select auth.uid()) and statusi = 'per_regjistrim');
drop policy if exists lexim on public.produktet_pa_kod;
create policy lexim on public.produktet_pa_kod for select to authenticated
  using ((select prodata_lejuar()) and (shitesja_id = (select auth.uid()) or (select prodata_roli()) in ('admin', 'depo', 'arka')));
drop policy if exists ndryshim on public.produktet_pa_kod;
create policy ndryshim on public.produktet_pa_kod for update to authenticated
  using ((select prodata_lejuar()) and (select prodata_roli()) in ('admin', 'depo'))
  with check ((select prodata_lejuar()) and (select prodata_roli()) in ('admin', 'depo'));
comment on table public.produktet_pa_kod is 'Produktet e shitura pa kod (⚡): presin regjistrimin e saktë të artikullit (067, 27.11.2026)';
