-- 099 (26.12.2026, kërkesë e Aguronit): porosia online e paguar përpara (Western Union…) mund të shitet me çmim 0.00
alter table public.produktet_pa_kod drop constraint produktet_pa_kod_cmimi_check;
alter table public.produktet_pa_kod add constraint produktet_pa_kod_cmimi_check check (cmimi > 0 or (cmimi = 0 and kanali = 'online'));
