-- 095 (25.12.2026, Aguroni): arka e ditës për Showroom Prishtinë (003) dhe Showroom Prizren (008) + "Porosi e veçantë" (Custom Order) te Minna online.

-- 1) Lloji i ri i porosisë: model që s'e kemi bërë më herët
do $mig$
declare c text;
begin
  select conname into strict c from pg_constraint where conrelid = 'public.minna_porosite'::regclass and contype = 'c' and pg_get_constraintdef(oid) like '%porosi_e_re%';
  execute format('alter table public.minna_porosite drop constraint %I', c);
end $mig$;
alter table public.minna_porosite add constraint minna_porosite_lloji_check check (lloji in ('ekzistues', 'i_ri', 'porosi_e_re', 'porosi_e_vecante'));

-- 2) Showroom-et shesin direkt në Pro-Data, prandaj shitjet e arkës së tyre lexohen nga prodata_shitjet (vetëm lexim).
--    Shitjet që i krijoi vetë ura nga faturat tona nuk numërohen dy herë (shitja_nr).
do $mig$
declare d text; a text := 'and regjistruar_koha >= v_prej and regjistruar_koha < v_deri), ''[]''::jsonb),';
begin
  d := pg_get_functiondef('public.arka_gjendja(text,date)'::regprocedure);
  if (length(d) - length(replace(d, a, ''))) / length(a) <> 1 then raise exception 'arka_gjendja: rreshti i faturave nuk u gjet saktësisht një herë'; end if;
  execute replace(d, a, left(a, -1) || '
      || case when p_magazina in (''003'', ''008'') then coalesce((select jsonb_agg(jsonb_build_object(''nr'', s.nr, ''koha'', null, ''shitesja'', nullif(btrim(s.agjenti), ''''),
                            ''menyra'', case when s.menyra_pagese ilike ''para te gat%'' then ''cash'' when s.menyra_pagese ~* ''pos'' then ''karte'' else ''banke'' end,
                            ''totali'', s.totali, ''kanali'', ''fizik'', ''prodata'', true) order by s.nr)
                           from prodata_shitjet s where s.magazina = p_magazina and coalesce(s.databaza, ''MINNA SH.P.K.'') = ''MINNA SH.P.K.''
                            and (s.data at time zone ''Europe/Belgrade'')::date = v_d
                            and not exists (select 1 from app_faturat x where x.shitja_nr = s.nr)), ''[]''::jsonb) else ''[]''::jsonb end,');
end $mig$;

-- 3) Stoku i Prizrenit në Pro-Data ka kodin MINNAPZ (dokumentet e shitjes kanë 008)
update public.prodata_pikat set magazinat = magazinat || '[{"db": "MINNA SH.P.K.", "mag": "MINNAPZ"}]'::jsonb
 where kodi = 'prizren' and not magazinat @> '[{"mag": "MINNAPZ"}]'::jsonb;
