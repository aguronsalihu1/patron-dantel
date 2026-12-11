-- 085 (10.12.2026): roboti i printimit (v0.5.0) zgjohet menjëherë kur shtohet një dokument, në vend që të presë kontrollin çdo 2 s.
-- RLS e printimet mbetet: përdoruesit shohin vetëm të vetat (admini të gjitha); roboti përdor çelësin e serverit.
alter publication supabase_realtime add table printimet;
