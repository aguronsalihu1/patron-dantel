-- Tyl knit si material bazik i 33-të (Aguroni, 10.12.2026). Ngjyrat ekzistojnë në Pro-Data si B-0000108/<nr>.
insert into materialet_bazike (kodi, emri, cmimi, njesia, rendi, aktiv) values ('B-0000108', 'Tyl knit', 8.00, 'M', 33, true) on conflict do nothing;
