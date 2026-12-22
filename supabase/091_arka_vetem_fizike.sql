-- 091 (22.12.2026, Aguroni): te "Arka e ditës" hyjnë vetëm shitjet fizike.
-- Porositë online paguhen te Tel-Post-i dhe paratë hyjnë në arkë si barazim (hyrje "Tel-Post"),
-- prandaj me shitjet online në listë pazari numërohej dy herë. Ditët e mbyllura mbeten siç janë (raporti i ruajtur).
do $mig$
declare v_def text; v_ri text;
begin
  v_def := pg_get_functiondef('public.arka_gjendja(text,date)'::regprocedure);
  if v_def like '%kanali is distinct from ''online''%' then return; end if;
  v_ri := replace(v_def, 'from app_faturat where magazina = p_magazina and statusi = ''regjistruar''',
                         'from app_faturat where magazina = p_magazina and statusi = ''regjistruar'' and kanali is distinct from ''online''');
  if v_ri = v_def then raise exception 'arka_gjendja: rreshti i faturave nuk u gjet, asgjë nuk u ndryshua'; end if;
  execute v_ri;
end $mig$;
