-- Hide gift SKUs that have no real packaged image or video artwork.
-- Existing gift history and balances remain intact.
begin;
update pulse_private.gift_catalog
set enabled = false
where sku in ('diamond', 'rocket', 'galaxy', 'saturn', 'castle')
  and enabled;
commit;
