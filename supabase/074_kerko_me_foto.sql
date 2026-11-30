-- 074 (30.11.2026): "🔎 Gjej artikullin" → 📷 Kërko me foto (kërkesë e Aguronit).
-- Çdo foto artikulli ka një "gjurmë" (vektor 384 numrash) nga modeli DINOv2-small, i llogaritur në PC-në e urës (ura/ura_fotot.js);
-- fotoja e kërkimit llogaritet në telefon me të njëjtin model. Fotot nuk dërgohen te asnjë shërbim i jashtëm.
create extension if not exists vector with schema extensions;

create table if not exists public.artikujt_fotot_vektor (
  foto_id uuid primary key references public.artikujt_fotot(id) on delete cascade,
  artikulli_id text,
  vektori extensions.vector(384) not null,
  modeli text not null default 'dinov2-small-q8',
  krijuar timestamptz not null default now()
);
create index if not exists artikujt_fotot_vektor_hnsw on public.artikujt_fotot_vektor using hnsw (vektori extensions.vector_cosine_ops);
alter table public.artikujt_fotot_vektor enable row level security;   -- shkruan vetëm ura (service role); lexohet vetëm përmes RPC-së

-- p_vektori = '[0.01, -0.2, …]' (384 numra). Kthen artikujt më të ngjashëm (një rresht për artikull, fotoja më e afërt).
create or replace function public.gjej_sipas_fotos(p_vektori text, p_limit integer default 24)
returns table(prodata_id text, kodi text, emri text, njesia text, cmimi numeric, rrenja text, sasia numeric, foto text, ngjashmeria numeric)
language sql stable security definer set search_path to 'public', 'extensions' as $$
  with q as (select p_vektori::extensions.vector(384) v where (select prodata_lejuar())),
  m as (
    select fv.foto_id, 1 - (fv.vektori <=> q.v) ngj
    from artikujt_fotot_vektor fv, q
    order by fv.vektori <=> q.v
    limit least(greatest(coalesce(p_limit, 24), 1), 100) * 4
  ), m1 as (   -- artikulli i fotos merret nga artikujt_fotot (i sotmi), jo nga vektori
    select distinct on (f.artikulli_id) f.artikulli_id, f.rruga, m.ngj from m join artikujt_fotot f on f.id = m.foto_id
    where f.artikulli_id is not null order by f.artikulli_id, m.ngj desc
  ), st as (
    select s.prodata_artikull_id id, sum(s.sasia) sasia from prodata_stoku s where s.magazina = '002' and s.prodata_artikull_id in (select artikulli_id from m1) group by 1
  )
  select a.prodata_id, a.kodi, a.emri, a.njesia, a.cmimi, rrenja_kodit(a.kodi), coalesce(st.sasia, 0), m1.rruga, round(m1.ngj::numeric, 3)
  from m1 join prodata_artikujt a on a.prodata_id = m1.artikulli_id left join st on st.id = a.prodata_id
  where coalesce(a.aktiv, true)
  order by m1.ngj desc
  limit least(greatest(coalesce(p_limit, 24), 1), 100)
$$;
revoke all on function public.gjej_sipas_fotos(text, integer) from public, anon;
grant execute on function public.gjej_sipas_fotos(text, integer) to authenticated;
