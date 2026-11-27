-- 066: mënyra e pagesës te faturat e aplikacionit (Aguroni, 26.11.2026)
-- Shitja fizike: cash, karte, western_union, moneygram, ria
-- Shitja online: cash (= para në dorë), banke, western_union, ria, moneygram
alter table public.app_faturat add column if not exists menyra_pagese text;
alter table public.app_faturat drop constraint if exists app_faturat_menyra_pagese_check;
alter table public.app_faturat add constraint app_faturat_menyra_pagese_check
  check (menyra_pagese is null or menyra_pagese in ('cash', 'karte', 'banke', 'western_union', 'moneygram', 'ria'));
comment on column public.app_faturat.menyra_pagese is 'Mënyra e pagesës që zgjodhi shitësja: cash (para në dorë), karte, banke, western_union, moneygram, ria. Bosh = faturat e vjetra.';
