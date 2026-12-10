-- 082 · Tel-Post te arka (10.12.2026): sugjerohen vetëm barazimet më të reja se barazimi i fundit i futur në arkë.
-- Barazimet më të vjetra janë marrë para se të nisej arka e re (në Excel), prandaj s'dalin më.
do $$ declare d text; k text := $q$and not exists (select 1 from arka_levizjet l where l.tp_nr = b.nr and not l.anuluar)$q$; begin
  d := pg_get_functiondef('public.arka_gjendja(text,date)'::regprocedure);
  if position('b2.data' in d) = 0 then
    if position(k in d) = 0 then raise exception 'nuk u gjet kushti i Tel-Post-it'; end if;
    d := replace(d, k, k || $q$
                        and b.data > coalesce((select max(b2.data) from tp_barazimet b2 join arka_levizjet l2 on l2.tp_nr = b2.nr and not l2.anuluar), '-infinity'::timestamptz)$q$);
    execute d;
  end if;
end $$;