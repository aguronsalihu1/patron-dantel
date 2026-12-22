-- 064_reklamat.sql — Analiza e reklamave Meta (Facebook + Instagram) për Molto Studios dhe Patron Dantel
-- Vetëm lexim nga Meta (çelësi ads_read te Edge Function Secrets: META_ADS_TOKEN).
-- Të dhënat i sheh vetëm Super Admini (prodata_roli() = 'admin'). Shkruan vetëm Edge Function-i (service role).

-- 1) Konfigurimi (pa asnjë leje për përdoruesit; vetëm service role)
create table if not exists public.reklamat_config (
  id int primary key default 1 check (id = 1),
  aktiv boolean not null default true,
  api_versioni text not null default 'v23.0',
  ditet_fillestare int not null default 90,     -- sa ditë mbrapa merren herën e parë
  ditet_rifreskimi int not null default 3,      -- çdo orë rifreskohen ditët e fundit (Meta i korrigjon)
  cron_sekret text not null default encode(extensions.gen_random_bytes(24), 'hex')
);
insert into public.reklamat_config (id) values (1) on conflict do nothing;
alter table public.reklamat_config enable row level security;

-- 2) Llogaritë e reklamave (zbulohen vetë nga çelësi; kompania caktohet një herë)
create table if not exists public.reklamat_llogarite (
  id text primary key,                 -- p.sh. act_123456789
  emri text,
  kompania text check (kompania in ('molto','patron')),
  monedha text,
  zona_kohore text,
  statusi_meta int,
  aktiv boolean not null default true,
  sinkronizuar timestamptz,
  gabimi_fundit text,
  krijuar timestamptz not null default now()
);

-- 3) Reklamat (emri, statusi, kreativi)
create table if not exists public.reklamat_lista (
  ad_id text primary key,
  llogaria_id text not null references public.reklamat_llogarite(id) on delete cascade,
  emri text,
  statusi text,                        -- ACTIVE, PAUSED, ...
  fushata_id text, fushata_emri text, objektivi text,
  grupi_id text, grupi_emri text,
  teksti text, titulli text,
  foto_url text,
  linku_postimit text,
  krijuar_meta timestamptz,
  perditesuar timestamptz not null default now()
);

-- 4) Statistikat ditore për çdo reklamë
create table if not exists public.reklamat_ditore (
  data date not null,
  ad_id text not null,
  llogaria_id text not null references public.reklamat_llogarite(id) on delete cascade,
  fushata_id text, fushata_emri text,
  grupi_id text, grupi_emri text,
  ad_emri text,
  objektivi text,
  shpenzimi numeric(12,2) not null default 0,
  shfaqje int not null default 0,       -- impressions
  arritja int not null default 0,       -- reach (njerëz unikë)
  frekuenca numeric(8,2),
  klikime int not null default 0,
  klikime_linku int not null default 0,
  mesazhe int not null default 0,       -- biseda të nisura (Messenger / IG DM / WhatsApp)
  leads int not null default 0,
  blerje int not null default 0,
  vlera_blerjeve numeric(12,2) not null default 0,
  angazhime int not null default 0,
  video_shikime int not null default 0,
  rezultate int not null default 0,     -- rezultati kryesor sipas objektivit
  rezultati_lloji text,                 -- mesazhe / leads / blerje / klikime / angazhime / arritja / video
  veprimet jsonb,                       -- të gjitha "actions" e papërpunuara nga Meta
  perditesuar timestamptz not null default now(),
  primary key (data, ad_id)
);
create index if not exists reklamat_ditore_llogaria_data on public.reklamat_ditore (llogaria_id, data desc);

-- 5) Ditari i sinkronizimit (për 🟢/🔴 në faqe)
create table if not exists public.reklamat_sinkronizimi (
  id bigint generated always as identity primary key,
  koha timestamptz not null default now(),
  statusi text not null,                -- ok / gabim / pa_token
  rreshta int,
  mesazhi text
);

-- 6) Analizat që shkruan Claude (çdo mëngjes)
create table if not exists public.reklamat_analizat (
  id bigint generated always as identity primary key,
  data date not null default current_date,
  kompania text check (kompania in ('molto','patron','te_dyja')),
  titulli text,
  teksti text not null,                 -- markdown i thjeshtë
  krijuar timestamptz not null default now()
);

-- RLS: vetëm Super Admini lexon; askush nga aplikacioni nuk shkruan
do $$
declare t text;
begin
  foreach t in array array['reklamat_llogarite','reklamat_lista','reklamat_ditore','reklamat_sinkronizimi','reklamat_analizat'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists lexim_admin on public.%I', t);
    execute format($p$create policy lexim_admin on public.%I for select to authenticated
                     using ((select public.prodata_roli()) = 'admin')$p$, t);
  end loop;
end $$;

-- 7) Vlerësimi: 7 ditët e fundit kundrejt 7 ditëve para tyre, për çdo reklamë
create or replace view public.reklamat_vleresimi with (security_invoker = true) as
with d as (
  select r.*, l.kompania,
         case when r.data > current_date - 7 then 'tani'
              when r.data > current_date - 14 then 'para' end as periudha
  from public.reklamat_ditore r
  join public.reklamat_llogarite l on l.id = r.llogaria_id
  where r.data > current_date - 14
),
a as (
  select kompania, llogaria_id, ad_id,
         max(ad_emri) ad_emri, max(fushata_emri) fushata_emri, max(rezultati_lloji) rezultati_lloji,
         sum(shpenzimi) filter (where periudha='tani') shpenzimi_7,
         sum(rezultate) filter (where periudha='tani') rezultate_7,
         sum(shfaqje)   filter (where periudha='tani') shfaqje_7,
         sum(arritja)   filter (where periudha='tani') arritja_7,
         sum(klikime_linku) filter (where periudha='tani') klikime_7,
         sum(mesazhe)   filter (where periudha='tani') mesazhe_7,
         sum(shpenzimi) filter (where periudha='para') shpenzimi_para,
         sum(rezultate) filter (where periudha='para') rezultate_para,
         sum(shfaqje)   filter (where periudha='para') shfaqje_para,
         sum(klikime_linku) filter (where periudha='para') klikime_para
  from d group by kompania, llogaria_id, ad_id
),
m as (  -- kosto mesatare për rezultat, për kompani dhe lloj rezultati
  select kompania, rezultati_lloji,
         sum(shpenzimi_7) / nullif(sum(rezultate_7), 0) kosto_mesatare
  from a group by kompania, rezultati_lloji
)
select a.*,
       round(a.shpenzimi_7 / nullif(a.rezultate_7, 0), 2) as kosto_per_rezultat,
       round(m.kosto_mesatare, 2) as kosto_mesatare_kompanise,
       round(a.shfaqje_7::numeric / nullif(a.arritja_7, 0), 2) as frekuenca_7,
       round(100.0 * a.klikime_7 / nullif(a.shfaqje_7, 0), 2) as ctr_7,
       round(100.0 * a.klikime_para / nullif(a.shfaqje_para, 0), 2) as ctr_para,
       case
         when coalesce(a.shpenzimi_7, 0) < 5 then 'pak'
         when coalesce(a.rezultate_7, 0) = 0 then 'djeg'
         when m.kosto_mesatare is not null and a.shpenzimi_7 / a.rezultate_7 > 2 * m.kosto_mesatare then 'djeg'
         when a.shfaqje_7::numeric / nullif(a.arritja_7, 0) > 3
           or (a.klikime_para > 0 and a.shfaqje_para > 0 and a.shfaqje_7 > 0
               and (a.klikime_7::numeric / a.shfaqje_7) < 0.7 * (a.klikime_para::numeric / a.shfaqje_para)) then 'lodhet'
         when m.kosto_mesatare is not null and a.shpenzimi_7 / a.rezultate_7 <= 0.8 * m.kosto_mesatare then 'ndez'
         else 'normal'
       end as vleresimi
from a left join m on m.kompania is not distinct from a.kompania and m.rezultati_lloji is not distinct from a.rezultati_lloji
where coalesce(a.shpenzimi_7, 0) > 0 or coalesce(a.shpenzimi_para, 0) > 0;

-- 8) Tërheqja automatike çdo orë (minuta 7) — Edge Function reklamat-sinkronizo
select cron.unschedule(jobid) from cron.job where jobname = 'reklamat_sinkronizo';
select cron.schedule('reklamat_sinkronizo', '7 * * * *', $c$
  select net.http_post(
    url := 'https://bzlqzlgwsrdnxudcvzfr.supabase.co/functions/v1/reklamat-sinkronizo',
    body := '{}'::jsonb,
    headers := jsonb_build_object('Content-Type','application/json',
                                  'x-cron-sekret', (select cron_sekret from public.reklamat_config where id = 1)),
    timeout_milliseconds := 120000)
$c$);
