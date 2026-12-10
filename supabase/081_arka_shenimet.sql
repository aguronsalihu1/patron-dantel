-- 081 · Shënimet e ditës te arka (09.12.2026, Aguroni): arka mban faqen hapur gjithë ditën dhe shënon çdo informacion
-- (klient që kthehet, mungesë malli, problem, porosi telefonike…). Shënimet lidhen me magazinën + datën (edhe para hapjes së arkës)
-- dhe dalin në raportin e mbylljes.

create table if not exists public.arka_shenimet (
  id uuid primary key default gen_random_uuid(),
  magazina text not null,
  data date not null default (now() at time zone 'Europe/Belgrade')::date,
  lloji text not null default 'Shënim' check (length(lloji) between 1 and 40),
  teksti text not null check (length(trim(teksti)) between 1 and 500),
  krijuar timestamptz not null default now(),
  krijuar_nga uuid default auth.uid(),
  krijuar_emri text,
  anuluar boolean not null default false
);
create index if not exists arka_shenimet_dita on public.arka_shenimet (magazina, data);
alter table public.arka_shenimet enable row level security;
drop policy if exists lexim on public.arka_shenimet;
create policy lexim on public.arka_shenimet for select to authenticated using (
  (select prodata_lejuar()) and ((select prodata_roli()) = 'admin'
    or ((select prodata_roli()) = 'arka' and magazina = any (array(select unnest(prodata_magazinat_e_mia()))))));
revoke insert, update, delete on public.arka_shenimet from anon, authenticated;

create or replace function public.arka_shenim_shto(p_magazina text, p_lloji text, p_teksti text) returns uuid
language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  perform arka_kontrollo(p_magazina);
  insert into arka_shenimet (magazina, lloji, teksti, krijuar_emri)
  values (p_magazina, coalesce(nullif(trim(p_lloji), ''), 'Shënim'), trim(p_teksti), (select emri from prodata_perdoruesit where user_id = auth.uid()))
  returning id into v_id;
  return v_id;
end $$;

create or replace function public.arka_shenim_anulo(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v_s public.arka_shenimet;
begin
  select * into v_s from arka_shenimet where id = p_id;
  if v_s.id is null then raise exception 'Shënimi nuk u gjet.'; end if;
  perform arka_kontrollo(v_s.magazina);
  if prodata_roli() <> 'admin' and v_s.krijuar_nga is distinct from auth.uid() then raise exception 'Vetëm kush e shkroi ose Super Admini e fshin.'; end if;
  if exists (select 1 from arka_ditet where magazina = v_s.magazina and data = v_s.data and statusi = 'mbyllur') and prodata_roli() <> 'admin' then
    raise exception 'Arka e kësaj dite është mbyllur.';
  end if;
  update arka_shenimet set anuluar = true where id = p_id;
end $$;

revoke all on function public.arka_shenim_shto(text, text, text), public.arka_shenim_anulo(uuid) from public, anon;
grant execute on function public.arka_shenim_shto(text, text, text), public.arka_shenim_anulo(uuid) to authenticated;

-- arka_gjendja kthen edhe 'shenimet' (dhe kështu hyjnë vetë në raportin e mbylljes)
do $$ declare d text; begin
  d := pg_get_functiondef('public.arka_gjendja(text,date)'::regprocedure);
  if position('''shenimet''' in d) = 0 then
    d := replace(d, $q$    'tp', case when$q$, $q$    'shenimet', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'koha', krijuar, 'lloji', lloji, 'teksti', teksti,
                            'emri', krijuar_emri, 'krijuar_nga', krijuar_nga) order by krijuar)
                           from arka_shenimet where magazina = p_magazina and data = v_d and not anuluar), '[]'::jsonb),
    'tp', case when$q$);
    execute d;
  end if;
end $$;

-- 081b: shpenzimet në arka_gjendja kthejnë edhe krijuar_nga (butoni ✕ del vetëm te kush e regjistroi ose Super Admini)
do $$ declare d text; begin
  d := pg_get_functiondef('public.arka_gjendja(text,date)'::regprocedure);
  if position('''emri'', krijuar_emri, ''shenim'', shenim, ''krijuar_nga''' in d) = 0 then
    d := replace(d, $q$'emri', krijuar_emri, 'shenim', shenim)$q$, $q$'emri', krijuar_emri, 'shenim', shenim, 'krijuar_nga', krijuar_nga)$q$);
    execute d;
  end if;
end $$;