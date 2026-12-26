-- 096 (26.12.2026, Aguroni): porosia online ruhet së pari "në pritje" (statusi 'hapur') dhe NUK shkon në Pro-Data / Tel-Post.
-- Klientët shpesh ndryshojnë mendim: deri te butoni "📮 Printo letrën e Tel-Postës" porosia ndryshohet ose fshihet lirisht nga shitësja.
-- Butoni 📮 = porosi_online_konfirmo: me një transaksion hyn komanda për Pro-Data dhe porosia lirohet për robotin e Tel-Post-it.
-- Shenjat ✅ (fleta e vogël, letra) i vë printimi i kryer nga roboti, jo klikimi.

-- 1) "pret" = roboti i Tel-Post-it nuk e merr (ai merr vetëm telposta_statusi is null)
alter table public.app_faturat drop constraint app_faturat_telposta_statusi_check;
alter table public.app_faturat add constraint app_faturat_telposta_statusi_check
  check (telposta_statusi = any (array['pret', 'ne_proces', 'derguar', 'gabim']));
alter table public.app_faturat add constraint app_faturat_online_pret_check
  check (not (kanali = 'online' and statusi = 'hapur' and telposta_statusi is distinct from 'pret'));

alter table public.app_faturat add column fleta_printuar timestamptz, add column letra_printuar timestamptz;
comment on column public.app_faturat.fleta_printuar is 'Kur doli fleta e vogël (80 mm) nga printeri; bosh pas çdo ndryshimi të porosisë';
comment on column public.app_faturat.letra_printuar is 'Kur doli letra e Tel-Post-it nga printeri A4';

-- 2) ✅ nga printimi i kryer
create or replace function public.printimi_shenoje() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_nr bigint;
begin
  begin
    if new.titulli ~ '^(Porosi online|Faturë) [0-9]{1,9}$' and new.printeri = 'arka-80' then
      v_nr := substring(new.titulli from '([0-9]+)$')::bigint;
      -- një fletë e dërguar para ndryshimit të fundit nuk vlen më
      update app_faturat set fleta_printuar = coalesce(new.kryer, now())
       where nr = v_nr and kanali = 'online' and (ndryshuar_koha is null or ndryshuar_koha <= new.krijuar);
    elsif new.titulli ~ '^Letra Tel-Post [0-9]{1,9}$' then
      v_nr := substring(new.titulli from '([0-9]+)$')::bigint;
      update app_faturat set letra_printuar = coalesce(new.kryer, now()) where nr = v_nr and kanali = 'online';
    end if;
  exception when others then raise warning 'printimi_shenoje %: %', new.titulli, sqlerrm;   -- printimi s'ndalet kurrë për shkak të shenjës
  end;
  return new;
end $$;
revoke all on function public.printimi_shenoje() from public, anon, authenticated;
create trigger printimi_shenoje after update of statusi on public.printimet
  for each row when (new.statusi = 'kryer' and old.statusi is distinct from 'kryer') execute function public.printimi_shenoje();

-- 3) 📮: Pro-Data + Tel-Post me një veprim (dy klikime = një regjistrim)
create or replace function public.porosi_online_konfirmo(p_id uuid, p_ndryshuar timestamptz, p_payload jsonb) returns public.app_faturat
language plpgsql security definer set search_path = public as $$
declare f app_faturat;
begin
  if not coalesce(prodata_lejuar(), false) or prodata_roli() not in ('admin', 'arka', 'shitese_online') then raise exception 'Nuk keni të drejtë për këtë veprim'; end if;
  select * into f from app_faturat where id = p_id and kanali = 'online' for update;
  if not found then raise exception 'Porosia nuk u gjet'; end if;
  if f.statusi = 'regjistruar' then return f; end if;
  if f.statusi <> 'hapur' then raise exception 'Porosia % nuk është në pritje (%)', f.nr, f.statusi; end if;
  if f.ndryshuar_koha is distinct from p_ndryshuar then raise exception 'Porosia % u ndryshua ndërkohë nga dikush tjetër. Shikoje edhe një herë.', f.nr; end if;
  if jsonb_typeof(p_payload->'rreshtat') is distinct from 'array' or jsonb_array_length(p_payload->'rreshtat') <> jsonb_array_length(f.rreshtat) then
    raise exception 'Porosia %: materialet nuk përputhen', f.nr; end if;
  insert into prodata_komandat (lloji, celesi_unik, payload, krijuar_nga) values ('porosi_shitje', 'PD-F' || f.nr, p_payload, auth.uid());
  update app_faturat set statusi = 'regjistruar', telposta_statusi = null, regjistruar_nga = auth.uid(), regjistruar_koha = now(), komanda_celesi = 'PD-F' || f.nr
   where id = p_id returning * into f;
  return f;
end $$;

-- 4) ✏️ ndryshimi i porosisë në pritje (versioni i vjetër → historiku; fleta e vjetër nuk vlen më)
create or replace function public.porosi_online_ndrysho(p_id uuid, p_ndryshuar timestamptz, p jsonb) returns public.app_faturat
language plpgsql security definer set search_path = public as $$
declare f app_faturat; n app_faturat; v_vjeter jsonb; x record; r jsonb;
begin
  if not coalesce(prodata_lejuar(), false) or prodata_roli() not in ('admin', 'arka', 'shitese_online') then raise exception 'Nuk keni të drejtë për këtë veprim'; end if;
  select * into f from app_faturat where id = p_id and kanali = 'online' for update;
  if not found then raise exception 'Porosia nuk u gjet'; end if;
  if f.statusi <> 'hapur' then raise exception 'Porosia % nuk është më në pritje: është regjistruar ose fshirë', f.nr; end if;
  if f.ndryshuar_koha is distinct from p_ndryshuar then raise exception 'Porosia % u ndryshua ndërkohë nga dikush tjetër. Hape edhe një herë.', f.nr; end if;
  if jsonb_typeof(p->'rreshtat') is distinct from 'array' or jsonb_array_length(p->'rreshtat') = 0 then raise exception 'Porosia s''ka materiale'; end if;
  n := jsonb_populate_record(f, (select jsonb_object_agg(key, value) from jsonb_each(p) where key in
    ('klienti_emri', 'klienti_telefoni', 'klienti_telefoni2', 'adresa', 'qyteti', 'shteti', 'eksport', 'shenim', 'koment_brendshem', 'pako_madhesia', 'pako_hapet',
     'pako_thyhet', 'pako_ndrrim', 'rreshtat', 'nentotali', 'zbritja_totali_p', 'totali', 'menyra_pagese', 'fotot')));
  v_vjeter := jsonb_build_object('koha', now(), 'nga', auth.uid(), 'rreshtat', f.rreshtat, 'totali', f.totali, 'nentotali', f.nentotali, 'zbritja_totali_p', f.zbritja_totali_p,
    'menyra_pagese', f.menyra_pagese, 'klienti_emri', f.klienti_emri, 'klienti_telefoni', f.klienti_telefoni, 'klienti_telefoni2', f.klienti_telefoni2,
    'adresa', f.adresa, 'qyteti', f.qyteti, 'shteti', f.shteti, 'shenim', f.shenim, 'fotot', f.fotot);
  update app_faturat set klienti_emri = n.klienti_emri, klienti_telefoni = n.klienti_telefoni, klienti_telefoni2 = n.klienti_telefoni2, adresa = n.adresa, qyteti = n.qyteti,
    shteti = n.shteti, eksport = n.eksport, shenim = n.shenim, koment_brendshem = n.koment_brendshem, pako_madhesia = n.pako_madhesia, pako_hapet = n.pako_hapet,
    pako_thyhet = n.pako_thyhet, pako_ndrrim = n.pako_ndrrim, rreshtat = n.rreshtat, nentotali = n.nentotali, zbritja_totali_p = n.zbritja_totali_p, totali = n.totali,
    menyra_pagese = n.menyra_pagese, fotot = n.fotot,
    historiku = coalesce(f.historiku, '[]'::jsonb) || v_vjeter, ndryshuar_koha = now(), ndryshuar_nga = auth.uid(), fleta_printuar = null
   where id = p_id returning * into f;
  -- lista "⚡ Pa kod" ndjek porosinë (si pasKorrigjimit te ura); produktet e reja pa kod i shton faqja
  for x in select id, pershkrimi from produktet_pa_kod where fatura_id = p_id and statusi = 'per_regjistrim' loop
    select e into r from jsonb_array_elements(f.rreshtat) e where (e->>'pa_kod')::boolean and regexp_replace(e->>'emri', '^Pa kod:\s*', '') = x.pershkrimi limit 1;
    if found then update produktet_pa_kod set sasia = (r->>'sasia')::numeric, cmimi = (r->>'cmimi')::numeric where id = x.id;
    else update produktet_pa_kod set statusi = 'anuluar' where id = x.id; end if;
  end loop;
  return f;
end $$;

-- 5) 🗑️ fshirja e porosisë në pritje: s'ka asgjë në Pro-Data / Tel-Post; te ne mbetet e shënuar "anuluar"
create or replace function public.porosi_online_fshi(p_id uuid, p_arsyeja text) returns public.app_faturat
language plpgsql security definer set search_path = public as $$
declare f app_faturat;
begin
  if not coalesce(prodata_lejuar(), false) or prodata_roli() not in ('admin', 'arka', 'shitese_online') then raise exception 'Nuk keni të drejtë për këtë veprim'; end if;
  select * into f from app_faturat where id = p_id and kanali = 'online' for update;
  if not found then raise exception 'Porosia nuk u gjet'; end if;
  if f.statusi = 'anuluar' then return f; end if;
  if f.statusi <> 'hapur' then raise exception 'Porosia % është regjistruar tashmë në Pro-Data: e fshin vetëm Super Admini', f.nr; end if;
  update app_faturat set statusi = 'anuluar', anuluar_koha = now(), anuluar_nga = auth.uid(), anulimi_arsyeja = left(nullif(trim(p_arsyeja), ''), 300)
   where id = p_id returning * into f;
  update produktet_pa_kod set statusi = 'anuluar' where fatura_id = p_id and statusi = 'per_regjistrim';
  return f;
end $$;
revoke all on function public.porosi_online_konfirmo(uuid, timestamptz, jsonb), public.porosi_online_ndrysho(uuid, timestamptz, jsonb), public.porosi_online_fshi(uuid, text) from public, anon;
grant execute on function public.porosi_online_konfirmo(uuid, timestamptz, jsonb), public.porosi_online_ndrysho(uuid, timestamptz, jsonb), public.porosi_online_fshi(uuid, text) to authenticated;

-- 6) letra printohet vetë 48 orë pas REGJISTRIMIT (porosia mund të ketë pritur disa ditë)
do $mig$
declare v text; r text;
begin
  v := pg_get_functiondef('public.letra_printo_vete()'::regprocedure);
  r := replace(v, 'new.krijuar > now()', 'coalesce(new.regjistruar_koha, new.krijuar) > now()');
  if r = v then raise exception 'letra_printo_vete: rreshti nuk u gjet'; end if; execute r;
  -- porositë në pritje nuk janë shitje te statistikat e klientëve
  v := pg_get_functiondef('public.stat_klientet(date,date,text[])'::regprocedure);
  r := replace(v, 'f.statusi <> ''anuluar''', 'f.statusi not in (''anuluar'', ''hapur'')');
  if r = v then raise exception 'stat_klientet: rreshti nuk u gjet'; end if; execute r;
end $mig$;

-- 7) shenjat ✅ për porositë e javës së fundit
update public.app_faturat f set fleta_printuar = p.k from (select substring(titulli from '([0-9]+)$')::bigint nr, max(coalesce(kryer, krijuar)) k from public.printimet
   where statusi = 'kryer' and printeri = 'arka-80' and titulli ~ '^(Porosi online|Faturë) [0-9]{1,9}$' and krijuar > now() - interval '8 days' group by 1) p where f.nr = p.nr and f.kanali = 'online';
update public.app_faturat f set letra_printuar = p.k from (select substring(titulli from '([0-9]+)$')::bigint nr, max(coalesce(kryer, krijuar)) k from public.printimet
   where statusi = 'kryer' and titulli ~ '^Letra Tel-Post [0-9]{1,9}$' and krijuar > now() - interval '8 days' group by 1) p where f.nr = p.nr and f.kanali = 'online';
