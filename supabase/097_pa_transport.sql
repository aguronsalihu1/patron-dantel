-- 097 (26.12.2026, kërkesë e Aguronit): kur klienti paguan përpara (Western Union, Ria, MoneyGram, bankë) posta nuk mbledh para për mallin,
-- dhe shitësja online mund ta heqë transportin, që shuma te posta të dalë 0.00 €.
alter table public.app_faturat add column pa_transport boolean not null default false;
comment on column public.app_faturat.pa_transport is 'Porosi online: transportin e Tel-Post e mbulojmë ne, postieri nuk e mbledh nga klienti';

do $mig$
declare v text; r text;
begin
  v := pg_get_functiondef('public.porosi_online_ndrysho(uuid,timestamptz,jsonb)'::regprocedure);
  r := replace(v, '''pako_thyhet'', ''pako_ndrrim'',', '''pako_thyhet'', ''pako_ndrrim'', ''pa_transport'',');
  if r = v then raise exception 'lista e fushave nuk u gjet'; end if; v := r;
  r := replace(v, 'pako_ndrrim = n.pako_ndrrim,', 'pako_ndrrim = n.pako_ndrrim, pa_transport = coalesce(n.pa_transport, false),');
  if r = v then raise exception 'update nuk u gjet'; end if; v := r;
  r := replace(v, '''menyra_pagese'', f.menyra_pagese,', '''menyra_pagese'', f.menyra_pagese, ''pa_transport'', f.pa_transport,');
  if r = v then raise exception 'historiku nuk u gjet'; end if;
  execute r;
end $mig$;
