-- 080 · Arka e ditës (09.12.2026, kërkesë e Aguronit):
-- hapja me numërimin e parave (prerjet), shitjet e ditës sipas mënyrës së pagesës, shpenzimet (app_shpenzimet),
-- hyrje/dalje parash (Tel-Post, pronari shton/merr, e-banking…), mbyllja me numërim dhe barazimi (salldo = 0),
-- raporti për email te pronarët. Nuk prek Pro-Data-n.

create table if not exists public.arka_ditet (
  id uuid primary key default gen_random_uuid(),
  magazina text not null,
  data date not null default (now() at time zone 'Europe/Belgrade')::date,
  statusi text not null default 'hapur' check (statusi in ('hapur', 'mbyllur')),
  hapur_koha timestamptz not null default now(),
  hapur_nga uuid default auth.uid(),
  hapur_emri text,
  fillimi_prerjet jsonb not null default '{}'::jsonb,
  fillimi numeric(12,2) not null default 0,
  mbyllur_koha timestamptz,
  mbyllur_nga uuid,
  mbyllur_emri text,
  fundi_prerjet jsonb,
  fundi numeric(12,2),
  pritej numeric(12,2),
  diferenca numeric(12,2),
  raporti jsonb,
  shenim text check (length(shenim) <= 500),
  unique (magazina, data)
);

create table if not exists public.arka_levizjet (
  id uuid primary key default gen_random_uuid(),
  dita_id uuid not null references public.arka_ditet(id) on delete cascade,
  lloji text not null check (lloji in ('hyrje', 'dalje')),
  kategoria text not null check (length(kategoria) between 1 and 60),
  ne_arke boolean not null default true,          -- false = paratë s'kalojnë nga sirtari (p.sh. e-banking direkt në bankë)
  shuma numeric(12,2) not null check (shuma > 0 and shuma < 1000000),
  pershkrimi text check (length(pershkrimi) <= 300),
  tp_nr text,                                      -- barazimi i Tel-Post-it, që të mos futet dy herë
  krijuar timestamptz not null default now(),
  krijuar_nga uuid default auth.uid(),
  krijuar_emri text,
  anuluar boolean not null default false
);
create index if not exists arka_levizjet_dita on public.arka_levizjet (dita_id);
create unique index if not exists arka_levizjet_tp on public.arka_levizjet (tp_nr) where tp_nr is not null and not anuluar;

alter table public.arka_ditet enable row level security;
alter table public.arka_levizjet enable row level security;
drop policy if exists lexim on public.arka_ditet;
create policy lexim on public.arka_ditet for select to authenticated using (
  (select prodata_lejuar()) and ((select prodata_roli()) = 'admin'
    or ((select prodata_roli()) = 'arka' and magazina = any (array(select unnest(prodata_magazinat_e_mia()))))));
drop policy if exists lexim on public.arka_levizjet;
create policy lexim on public.arka_levizjet for select to authenticated using (
  exists (select 1 from public.arka_ditet d where d.id = dita_id));   -- RLS e arka_ditet vendos
-- Shkrimi bëhet vetëm me funksionet më poshtë.
revoke insert, update, delete on public.arka_ditet, public.arka_levizjet from anon, authenticated;

-- Shuma e parave nga prerjet: {"0.05": 3, "10": 2, …, "tjeter": 1.5}
create or replace function public.arka_prerjet_shuma(p jsonb) returns numeric
language sql immutable set search_path = public as $$
  select coalesce(round(sum(case when k = 'tjeter' then v::numeric else k::numeric * v::numeric end), 2), 0)
    from jsonb_each_text(coalesce(p, '{}'::jsonb)) as e(k, v)
   where (k = 'tjeter' and v ~ '^[0-9]{1,7}(\.[0-9]{1,2})?$')
      or (k in ('0.01','0.02','0.05','0.1','0.2','0.5','1','2','5','10','20','50','100','200','500') and v ~ '^[0-9]{1,6}$')
$$;

create or replace function public.arka_kontrollo(p_magazina text) returns void
language plpgsql stable security definer set search_path = public as $$
begin
  if not prodata_lejuar() or coalesce(prodata_roli(), '') not in ('admin', 'arka') then
    raise exception 'Vetëm arka dhe Super Admini e përdorin arkën e ditës.';
  end if;
  if prodata_roli() <> 'admin' and not (p_magazina = any (prodata_magazinat_e_mia())) then
    raise exception 'Kjo arkë nuk i përket departamentit tuaj.';
  end if;
end $$;

-- Gjithçka për një ditë të një arke: dita, dita e kaluar, shitjet, shpenzimet, lëvizjet, Tel-Post-i pa u futur
create or replace function public.arka_gjendja(p_magazina text, p_data date default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_sot date := (now() at time zone 'Europe/Belgrade')::date;
  v_d date := coalesce(p_data, v_sot);
  v_prej timestamptz := (v_d::timestamp) at time zone 'Europe/Belgrade';
  v_deri timestamptz := ((v_d + 1)::timestamp) at time zone 'Europe/Belgrade';
  v_dita public.arka_ditet;
begin
  perform arka_kontrollo(p_magazina);
  select * into v_dita from arka_ditet where magazina = p_magazina and data = v_d;
  return jsonb_build_object(
    'data', v_d, 'sot', v_sot, 'tani', now(),
    'dita', case when v_dita.id is null then null else to_jsonb(v_dita) end,
    'dje', (select jsonb_build_object('id', id, 'data', data, 'statusi', statusi, 'fundi', fundi, 'fundi_prerjet', fundi_prerjet)
              from arka_ditet where magazina = p_magazina and data < v_d order by data desc limit 1),
    'te_hapura', coalesce((select jsonb_agg(data order by data) from arka_ditet
                            where magazina = p_magazina and statusi = 'hapur' and data < v_d), '[]'::jsonb),
    'faturat', coalesce((select jsonb_agg(jsonb_build_object('nr', nr, 'koha', regjistruar_koha, 'shitesja', shitesja_emri,
                            'menyra', coalesce(menyra_pagese, 'cash'), 'totali', totali, 'klienti', klienti_emri, 'kanali', kanali)
                            order by regjistruar_koha)
                           from app_faturat where magazina = p_magazina and statusi = 'regjistruar'
                            and regjistruar_koha >= v_prej and regjistruar_koha < v_deri), '[]'::jsonb),
    'shpenzimet', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'koha', krijuar, 'kategoria', kategoria,
                            'pershkrimi', pershkrimi, 'shuma', shuma, 'emri', krijuar_emri, 'shenim', shenim) order by krijuar)
                           from app_shpenzimet where magazina = p_magazina and not anuluar
                            and krijuar >= v_prej and krijuar < v_deri), '[]'::jsonb),
    'levizjet', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'koha', krijuar, 'lloji', lloji, 'kategoria', kategoria,
                            'ne_arke', ne_arke, 'shuma', shuma, 'pershkrimi', pershkrimi, 'tp_nr', tp_nr, 'emri', krijuar_emri,
                            'krijuar_nga', krijuar_nga) order by krijuar)
                           from arka_levizjet where dita_id = v_dita.id and not anuluar), '[]'::jsonb),
    -- Tel-Post: vetëm arka e Patronit (002) i merr paratë e postës
    'tp', case when p_magazina <> '002' then '[]'::jsonb else
            coalesce((select jsonb_agg(jsonb_build_object('nr', b.nr, 'data', b.data, 'shuma', b.produkti, 'total', b.total,
                        'sherbimi', b.sherbimi) order by b.data)
                       from tp_barazimet b
                      where b.data > now() - interval '4 days' and coalesce(b.produkti, 0) > 0
                        and not exists (select 1 from arka_levizjet l where l.tp_nr = b.nr and not l.anuluar)), '[]'::jsonb) end
  );
end $$;

-- Sa duhet të ketë sirtari sipas llogarisë: fillimi + shitjet cash + hyrjet në arkë − shpenzimet − daljet nga arka
create or replace function public.arka_pritet(p_fillimi numeric, g jsonb) returns numeric
language sql immutable set search_path = public as $$
  select round(coalesce(p_fillimi, 0)
    + coalesce((select sum((f->>'totali')::numeric) from jsonb_array_elements(g->'faturat') f where f->>'menyra' = 'cash'), 0)
    + coalesce((select sum((l->>'shuma')::numeric) from jsonb_array_elements(g->'levizjet') l
                 where l->>'lloji' = 'hyrje' and (l->>'ne_arke')::boolean), 0)
    - coalesce((select sum((l->>'shuma')::numeric) from jsonb_array_elements(g->'levizjet') l
                 where l->>'lloji' = 'dalje' and (l->>'ne_arke')::boolean), 0)
    - coalesce((select sum((s->>'shuma')::numeric) from jsonb_array_elements(g->'shpenzimet') s), 0), 2)
$$;

create or replace function public.arka_hap(p_magazina text, p_prerjet jsonb, p_shenim text default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare v_sot date := (now() at time zone 'Europe/Belgrade')::date; v_id uuid; v_vjeter date;
begin
  perform arka_kontrollo(p_magazina);
  select data into v_vjeter from arka_ditet where magazina = p_magazina and statusi = 'hapur' and data < v_sot order by data limit 1;
  if v_vjeter is not null then
    raise exception 'Arka e datës % nuk është mbyllur. Mbylleni atë më parë.', to_char(v_vjeter, 'DD.MM.YYYY');
  end if;
  insert into arka_ditet (magazina, data, hapur_emri, fillimi_prerjet, fillimi, shenim)
  values (p_magazina, v_sot, (select emri from prodata_perdoruesit where user_id = auth.uid()), coalesce(p_prerjet, '{}'::jsonb),
          arka_prerjet_shuma(p_prerjet), nullif(trim(p_shenim), ''))
  on conflict (magazina, data) do nothing
  returning id into v_id;
  if v_id is null then raise exception 'Arka e sotme është hapur tashmë.'; end if;
  return v_id;
end $$;

create or replace function public.arka_levizje_shto(p_dita uuid, p_lloji text, p_kategoria text, p_ne_arke boolean,
  p_shuma numeric, p_pershkrimi text default null, p_tp_nr text default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare v_d public.arka_ditet; v_id uuid;
begin
  select * into v_d from arka_ditet where id = p_dita for update;
  if v_d.id is null then raise exception 'Arka nuk u gjet.'; end if;
  perform arka_kontrollo(v_d.magazina);
  if v_d.statusi <> 'hapur' then raise exception 'Arka e kësaj dite është mbyllur.'; end if;
  if p_tp_nr is not null and exists (select 1 from arka_levizjet where tp_nr = p_tp_nr and not anuluar) then
    raise exception 'Ky barazim i Tel-Post-it është futur tashmë në arkë.';
  end if;
  insert into arka_levizjet (dita_id, lloji, kategoria, ne_arke, shuma, pershkrimi, tp_nr, krijuar_emri)
  values (p_dita, p_lloji, trim(p_kategoria), coalesce(p_ne_arke, true), round(p_shuma, 2), nullif(trim(p_pershkrimi), ''),
          nullif(trim(p_tp_nr), ''), (select emri from prodata_perdoruesit where user_id = auth.uid()))
  returning id into v_id;
  return v_id;
end $$;

create or replace function public.arka_levizje_anulo(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v_l public.arka_levizjet; v_d public.arka_ditet;
begin
  select * into v_l from arka_levizjet where id = p_id;
  if v_l.id is null then raise exception 'Lëvizja nuk u gjet.'; end if;
  select * into v_d from arka_ditet where id = v_l.dita_id for update;
  perform arka_kontrollo(v_d.magazina);
  if v_d.statusi <> 'hapur' then raise exception 'Arka e kësaj dite është mbyllur.'; end if;
  if prodata_roli() <> 'admin' and v_l.krijuar_nga is distinct from auth.uid() then
    raise exception 'Vetëm kush e regjistroi ose Super Admini e anulon.';
  end if;
  update arka_levizjet set anuluar = true where id = p_id;
end $$;

create or replace function public.arka_mbyll(p_dita uuid, p_prerjet jsonb, p_shenim text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_d public.arka_ditet; g jsonb; v_fundi numeric; v_pritet numeric;
begin
  select * into v_d from arka_ditet where id = p_dita for update;
  if v_d.id is null then raise exception 'Arka nuk u gjet.'; end if;
  if v_d.statusi <> 'hapur' then raise exception 'Kjo arkë është mbyllur tashmë.'; end if;
  g := arka_gjendja(v_d.magazina, v_d.data);   -- kontrollon edhe rolin/departamentin
  v_fundi := arka_prerjet_shuma(p_prerjet);
  v_pritet := arka_pritet(v_d.fillimi, g);
  if v_fundi <> v_pritet and coalesce(trim(p_shenim), '') = '' then
    raise exception 'Ka diferencë prej % €: shkruani arsyen te shënimi.', to_char(v_fundi - v_pritet, 'FM999990.00');
  end if;
  update arka_ditet set statusi = 'mbyllur', mbyllur_koha = now(), mbyllur_nga = auth.uid(),
         mbyllur_emri = (select emri from prodata_perdoruesit where user_id = auth.uid()),
         fundi_prerjet = coalesce(p_prerjet, '{}'::jsonb), fundi = v_fundi, pritej = v_pritet, diferenca = v_fundi - v_pritet,
         raporti = g - 'tp' - 'dje' - 'te_hapura' - 'dita',
         shenim = coalesce(nullif(trim(p_shenim), ''), shenim)
   where id = p_dita;
  return jsonb_build_object('fundi', v_fundi, 'pritej', v_pritet, 'diferenca', v_fundi - v_pritet);
end $$;

-- Vetëm Super Admini e rihap një arkë të mbyllur (p.sh. u harrua një shpenzim)
create or replace function public.arka_rihap(p_dita uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not prodata_lejuar() or prodata_roli() is distinct from 'admin' then raise exception 'Vetëm Super Admini e rihap arkën.'; end if;
  update arka_ditet set statusi = 'hapur', mbyllur_koha = null, mbyllur_nga = null, mbyllur_emri = null,
         fundi_prerjet = null, fundi = null, pritej = null, diferenca = null, raporti = null
   where id = p_dita and statusi = 'mbyllur';
  if not found then raise exception 'Arka nuk u gjet ose është e hapur.'; end if;
end $$;

revoke all on function public.arka_kontrollo(text), public.arka_gjendja(text, date), public.arka_hap(text, jsonb, text),
  public.arka_levizje_shto(uuid, text, text, boolean, numeric, text, text), public.arka_levizje_anulo(uuid),
  public.arka_mbyll(uuid, jsonb, text), public.arka_rihap(uuid), public.arka_prerjet_shuma(jsonb), public.arka_pritet(numeric, jsonb)
  from public, anon;
grant execute on function public.arka_gjendja(text, date), public.arka_hap(text, jsonb, text),
  public.arka_levizje_shto(uuid, text, text, boolean, numeric, text, text), public.arka_levizje_anulo(uuid),
  public.arka_mbyll(uuid, jsonb, text), public.arka_rihap(uuid), public.arka_prerjet_shuma(jsonb), public.arka_pritet(numeric, jsonb)
  to authenticated;
