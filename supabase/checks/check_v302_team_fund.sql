-- Read-only verification. Then use actual player/staff test accounts for role tests.
SELECT relname,relrowsecurity FROM pg_class WHERE oid IN ('public.team_fund_pools'::regclass,'public.team_fund_items'::regclass,'public.team_fund_entries'::regclass);
SELECT has_table_privilege('anon','public.team_fund_pools','SELECT') AS anon_read_expected_false,
       has_table_privilege('authenticated','public.team_fund_pools','UPDATE') AS direct_balance_update_expected_false,
       has_column_privilege('authenticated','public.team_fund_items','purchased_cents','UPDATE') AS direct_purchase_update_expected_false,
       has_column_privilege('authenticated','public.team_fund_entries','amount_cents','INSERT') AS staff_insert_grant_expected_true,
       has_function_privilege('authenticated','kadro_private.apply_team_fund_entry_v302()','EXECUTE') AS direct_trigger_expected_false;
SELECT p.currency,p.collected_cents,p.spent_cents,coalesce(sum(e.amount_cents) FILTER (WHERE e.kind='contribution'),0) AS ledger_collected,coalesce(sum(e.amount_cents) FILTER (WHERE e.kind='purchase'),0) AS ledger_spent
FROM public.team_fund_pools p LEFT JOIN public.team_fund_entries e ON e.currency=p.currency GROUP BY p.currency,p.collected_cents,p.spent_cents;
SELECT tablename,policyname,cmd,permissive FROM pg_policies WHERE schemaname='public' AND (tablename LIKE 'team_fund_%' OR tablename='match_attendance') ORDER BY tablename,policyname;
