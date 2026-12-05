-- 076 (05.12.2026): paneli "🏬 Shitje fizike" te 🛒 Shitjet (kërkesë e Aguronit, si paneli i Tel-Post-it).
-- Për rreshtat e faturave: grupi (origjina), nëngrupi (lloji i materialit), njësia dhe kodi rrënjë i çdo artikulli. Vetëm lexim.
create or replace function public.artikujt_grupet(p_ids text[])
returns table(prodata_id text, kodi text, emri text, njesia text, rrenja text, grupi text, nengrupi text)
language sql stable security definer set search_path to 'public' as $$
  select a.prodata_id, a.kodi, a.emri, a.njesia, rrenja_kodit(a.kodi), grupi_artikullit(a.kodi, a.emri, a.cmimi), nengrupi_artikullit(a.kodi, a.emri, a.cmimi)
  from prodata_artikujt a
  where a.prodata_id = any(p_ids) and (select prodata_lejuar())
$$;
revoke all on function public.artikujt_grupet(text[]) from public, anon;
grant execute on function public.artikujt_grupet(text[]) to authenticated;
