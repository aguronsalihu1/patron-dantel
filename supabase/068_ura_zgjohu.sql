-- 068 (28.11.2026): ura e shkrimit zgjohet menjëherë kur vjen një komandë e re (Supabase Realtime),
-- në vend që të presë deri në 5 s. Kontrolli çdo 5 s mbetet si rezervë. Klientët e tjerë shohin vetëm sipas RLS.
alter publication supabase_realtime add table public.prodata_komandat;
alter publication supabase_realtime add table public.regjistrimet_mallit;
