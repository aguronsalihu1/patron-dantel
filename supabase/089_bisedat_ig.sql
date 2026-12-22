-- 089_bisedat_ig — bisedat e Instagram-it të Patron Dantel, që i dërgon vetë Meta me webhook (21.12.2026).
-- VETËM LEXIM: asnjë mesazh nuk dërgohet nga ky sistem. Të dhëna personale të klientëve: i sheh vetëm Super Admini.

-- Fjala e verifikimit për webhook-un (e vendos Aguroni edhe te paneli i Meta-s; nuk është sekret i rëndë)
alter table public.reklamat_config add column if not exists webhook_token text not null default replace(gen_random_uuid()::text, '-', '');

-- Një bisedë = një klient (ID-ja e tij në Instagram për faqen tonë)
create table if not exists public.bisedat_ig (
  klienti_id text primary key,
  ig_id text not null,                       -- llogaria jonë (@patrondantel)
  klienti_emri text,                         -- username-i, nëse Meta e jep
  klienti_foto text,
  e_para timestamptz,                        -- mesazhi i parë që kemi parë
  e_fundit timestamptz,                      -- mesazhi i fundit (kushdo)
  e_fundit_klienti timestamptz,              -- mesazhi i fundit i klientit
  e_fundit_stafi timestamptz,                -- përgjigjja e fundit e stafit
  teksti_fundit text,
  nga_fundit text check (nga_fundit in ('klienti','stafi')),
  pa_pergjigje boolean not null default false,
  pret_qe_nga timestamptz,                   -- që kur pret klienti (mesazhi i parë pa përgjigje)
  mesazhe_klienti int not null default 0,
  mesazhe_stafi int not null default 0,
  ad_id text,                                -- nëse biseda nisi nga një reklamë
  ad_titulli text,
  lexuar_nga_klienti timestamptz,
  perditesuar timestamptz not null default now()
);
create index if not exists bisedat_ig_e_fundit on public.bisedat_ig (e_fundit desc);
create index if not exists bisedat_ig_pa_pergjigje on public.bisedat_ig (pa_pergjigje, pret_qe_nga) where pa_pergjigje;

create table if not exists public.bisedat_ig_mesazhet (
  mid text primary key,
  klienti_id text not null references public.bisedat_ig(klienti_id) on delete cascade,
  koha timestamptz not null,
  nga text not null check (nga in ('klienti','stafi')),
  teksti text,
  bashkengjitje text,                        -- lloji: image / video / audio / share / story_mention ...
  pergjigje_per text,                        -- mid i mesazhit që i përgjigjet
  ad_id text,
  fshire boolean not null default false,
  koha_pergjigjes_sek int,                   -- për mesazhin e stafit: sa pas mesazhit të pa-përgjigjur të klientit
  krijuar timestamptz not null default now()
);
create index if not exists bisedat_ig_mesazhet_koha on public.bisedat_ig_mesazhet (koha desc);
create index if not exists bisedat_ig_mesazhet_klienti on public.bisedat_ig_mesazhet (klienti_id, koha desc);

-- Ditari i webhook-ut (pa tekst mesazhesh), për të parë që Meta po dërgon
create table if not exists public.bisedat_ig_ditari (
  id bigserial primary key,
  koha timestamptz not null default now(),
  lloji text,
  mesazhi text
);

alter table public.bisedat_ig enable row level security;
alter table public.bisedat_ig_mesazhet enable row level security;
alter table public.bisedat_ig_ditari enable row level security;
create policy lexim_admin on public.bisedat_ig for select to authenticated using ((select public.prodata_roli()) = 'admin');
create policy lexim_admin on public.bisedat_ig_mesazhet for select to authenticated using ((select public.prodata_roli()) = 'admin');
create policy lexim_admin on public.bisedat_ig_ditari for select to authenticated using ((select public.prodata_roli()) = 'admin');

-- Live te faqja (Realtime respekton RLS: vetëm admini)
alter publication supabase_realtime add table public.bisedat_ig, public.bisedat_ig_mesazhet;

-- Ruaj një mesazh dhe përditëso bisedën në një hap (e thërret vetëm webhook-u me service role)
create or replace function public.bisedat_ig_ruaj(
  p_mid text, p_klienti text, p_ig text, p_koha timestamptz, p_nga text, p_teksti text,
  p_bashk text, p_pergjigje_per text, p_ad_id text, p_ad_titulli text
) returns void language plpgsql security definer set search_path = public as $$
declare b public.bisedat_ig; v_sek int;
begin
  insert into bisedat_ig (klienti_id, ig_id, e_para, e_fundit) values (p_klienti, p_ig, p_koha, p_koha)
    on conflict (klienti_id) do nothing;
  select * into b from bisedat_ig where klienti_id = p_klienti for update;
  if exists (select 1 from bisedat_ig_mesazhet where mid = p_mid) then return; end if;   -- Meta e përsërit ndonjëherë
  if p_nga = 'stafi' and b.pa_pergjigje and b.pret_qe_nga is not null and p_koha >= b.pret_qe_nga then
    v_sek := extract(epoch from p_koha - b.pret_qe_nga)::int;
  end if;
  insert into bisedat_ig_mesazhet (mid, klienti_id, koha, nga, teksti, bashkengjitje, pergjigje_per, ad_id, koha_pergjigjes_sek)
    values (p_mid, p_klienti, p_koha, p_nga, p_teksti, p_bashk, p_pergjigje_per, p_ad_id, v_sek);
  if p_koha >= coalesce(b.e_fundit, p_koha) then
    update bisedat_ig set e_fundit = p_koha, teksti_fundit = coalesce(p_teksti, '[' || coalesce(p_bashk, 'mesazh') || ']'), nga_fundit = p_nga
      where klienti_id = p_klienti;
  end if;
  if p_nga = 'klienti' then
    update bisedat_ig set mesazhe_klienti = mesazhe_klienti + 1, e_fundit_klienti = greatest(e_fundit_klienti, p_koha),
      pret_qe_nga = case when pa_pergjigje then pret_qe_nga else p_koha end, pa_pergjigje = true,
      ad_id = coalesce(ad_id, p_ad_id), ad_titulli = coalesce(ad_titulli, p_ad_titulli),
      e_para = least(e_para, p_koha), perditesuar = now()
      where klienti_id = p_klienti;
  else
    update bisedat_ig set mesazhe_stafi = mesazhe_stafi + 1, e_fundit_stafi = greatest(e_fundit_stafi, p_koha),
      pa_pergjigje = false, pret_qe_nga = null, e_para = least(e_para, p_koha), perditesuar = now()
      where klienti_id = p_klienti;
  end if;
end $$;
revoke all on function public.bisedat_ig_ruaj from public, anon, authenticated;
