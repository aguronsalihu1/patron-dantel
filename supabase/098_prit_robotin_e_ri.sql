-- 098 (26.12.2026): roboti 0.6.0 i Tel-Post-it s'e njeh parapagimin / pa_transport dhe do t'i kërkonte klientit shumën e plotë.
-- Derisa të riniset me 0.7.0, këto porosi nuk konfirmohen. Bllokimi bie vetë sapo roboti e shkruan versionin e ri.
do $mig$
declare v text; r text;
begin
  v := pg_get_functiondef('public.porosi_online_konfirmo(uuid,timestamptz,jsonb)'::regprocedure);
  r := replace(v, '  insert into prodata_komandat', '  if (f.pa_transport or f.menyra_pagese in (''banke'', ''western_union'', ''moneygram'', ''ria'')) and f.shteti in (''Kosovë'', ''Shqipëri'', ''Maqedoni e Veriut'')
     and exists (select 1 from telposta_robot where id = 1 and versioni = ''telposta 0.6.0'') then
    raise exception ''Porosia % mbetet në pritje: roboti i Tel-Post-it duhet të riniset një herë që posta të marrë shumën e saktë. Njofto Aguronin.'', f.nr; end if;
  insert into prodata_komandat');
  if r = v then raise exception 'vendi nuk u gjet'; end if;
  execute r;
end $mig$;